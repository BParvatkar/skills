# Validation Service Reference

The validation service centralises existence checks and business rule validation
that require a DAO call. It keeps the main service free of null-checking logic
and ensures validation is reusable across the service and guards.

Create it on demand — only when the module needs existence checks or rule
validation that involves a database query. Not every module needs one.

---

## File location and naming

```
src/modules/<module>/<module>-validation.service.ts
```

Class name: `<ModuleName>ValidationService`
Export: named, not default.

---

## Injectable pattern

```typescript
@Injectable()
export class CollectionValidationService {
  constructor(private readonly collectionDao: CollectionDao) {}
}
```

- `@Injectable()` always
- Injects the module's own DAO as the primary dependency
- May inject another module's validation service if cross-module existence
  checks are needed — only when the plan explicitly requires it
- Never injects the main service of its own module (circular dependency)

---

## Method naming

Two naming patterns depending on what the method returns:

| Pattern                | Returns           | Use when                                      |
| ---------------------- | ----------------- | --------------------------------------------- |
| `getValidated<Entity>` | `Promise<Entity>` | Caller needs the fetched entity               |
| `validate<RuleName>`   | `Promise<void>`   | Pure rule check — caller needs no entity back |

```typescript
// Returns the entity — caller uses it directly, no second DAO call needed
async getValidatedCollection(externalId: string): Promise<CollectionEntity>

// Pure rule check — throws if violated, returns nothing
async validateNameAvailable(
  name: string,
  privacyType: PrivacyType,
  ownerId: string | null,
): Promise<void>
```

Access modifier (public vs private) is determined by usage — no default
assumption either way.

---

## Method patterns

### getValidated\<Entity\> — existence check + return

Fetches the entity, throws if not found, returns the entity so the caller
does not need a second DAO call.

```typescript
async getValidatedCollection(externalId: string): Promise<CollectionEntity> {
  const collection = await this.collectionDao.findOneByExternalId(externalId);
  if (!collection) {
    throw new NotFoundException(CollectionErrors.NOT_FOUND_COLLECTION);
  }
  return collection;
}
```

- Always throws the appropriate NestJS exception with the error constant
- Never returns `null` — the point of this method is to guarantee the entity
  exists or throw
- Use `NotFoundException` for existence checks unless the business context
  requires a different status code

### validate\<RuleName\> — rule check, void

Queries to check a business rule. Throws if the rule is violated, returns
void if the rule passes.

```typescript
async validateNameAvailable(
  name: string,
  privacyType: PrivacyType,
  ownerId: string | null,
): Promise<void> {
  const collection = await this.collectionDao.findOne(name, privacyType, ownerId);
  if (collection) {
    throw new ConflictException(
      CollectionErrors.CONFLICT_COLLECTION_WITH_NAME_ALREADY_EXISTS,
    );
  }
}
```

- Always use error constants from `<module>.errors.ts` — never inline strings
- The method name describes the rule, not the query (`validateNameAvailable`
  not `checkIfNameExists`)

---

## How the main service uses it

The validation service is called before any DAO writes. The main service
injects both the DAO and the validation service.

```typescript
@Injectable()
export class CollectionsService {
  constructor(
    private readonly collectionDao: CollectionDao,
    private readonly collectionValidationService: CollectionValidationService,
  ) {}

  async createCollection(requester: RequesterDto, dto: CreateCollectionRequestDto): Promise<CollectionResponseDto> {
    // Rule check — throws if name is taken
    await this.collectionValidationService.validateNameAvailable(dto.name, dto.privacyType, requester.id);

    const entity = await this.collectionDao.create(dto, requester.id);
    return this.convertCollectionToResponse(entity);
  }

  async getCollection(externalId: string): Promise<CollectionResponseDto> {
    // Existence check — throws NotFoundException if not found, returns entity
    const entity = await this.collectionValidationService.getValidatedCollection(externalId);
    return this.convertCollectionToResponse(entity);
  }
}
```

- Validation calls always come before DAO write calls
- When using `getValidated<Entity>`, the service uses the returned entity
  directly — never calls the DAO again for the same record

---

## How guards use it

Guards may use the validation service when they need a validated entity on
the request object. The guard injects the validation service directly.

```typescript
@Injectable()
export class CollectionGuard implements CanActivate {
  constructor(private readonly collectionValidationService: CollectionValidationService) {}

  async canActivate(context: ExecutionContext): Promise<boolean> {
    const request = context.switchToHttp().getRequest();
    const externalId = request.params.id;

    // Fetches, validates existence, attaches to request
    request.collection = await this.collectionValidationService.getValidatedCollection(externalId);

    return true;
  }
}
```

- The guard uses `getValidated<Entity>` to both validate existence and attach
  the entity to the request in one call
- When a guard uses the validation service this way, the main service receives
  the pre-fetched entity from the controller and does not call the validation
  service again for existence

---

## Cross-module validation

When validating that a related entity from another module exists, inject that
module's validation service — not its DAO.

```typescript
@Injectable()
export class CollectionValidationService {
  constructor(
    private readonly collectionDao: CollectionDao,
    private readonly userValidationService: UserValidationService,
  ) {}

  async validateRequesterIsEligible(requesterId: string): Promise<UserEntity> {
    // Delegates existence check to the user module's validation service
    const user = await this.userValidationService.getValidatedUser(requesterId);
    if (!user.isEligibleRequester) {
      throw new ForbiddenException(CollectionErrors.FORBIDDEN_CREATE_COLLECTION_FOR_REQUESTER);
    }
    return user;
  }
}
```

- Never import another module's DAO directly
- The cross-module validation service must be exported from its module and
  imported in the current module — confirm this is set up in the module file

---

## Module registration

Register the validation service in `providers` only when it is used. If a
guard also uses it, it must be in `providers` so the guard can inject it.

```typescript
@Module({
  providers: [
    CollectionsService,
    CollectionValidationService, // ← add when created
    CollectionDao,
  ],
})
export class CollectionsModule {}
```

---

## What the validation service must not do

- Never map entities to response DTOs — that is the main service's job
- Never call the main service — that creates a circular dependency
- Never contain business logic beyond validation — if a check leads to a
  transformation or write, that belongs in the main service
- Never inline exception message strings — always use error constants

---

## Common mistakes

```typescript
// ✗ Wrong — null check in the main service
async getCollection(externalId: string): Promise<CollectionResponseDto> {
  const entity = await this.collectionDao.findOneByExternalId(externalId);
  if (!entity) throw new NotFoundException(CollectionErrors.NOT_FOUND_COLLECTION);
  return this.convertCollectionToResponse(entity);
}
// ✓ Correct — existence check delegated to validation service
async getCollection(externalId: string): Promise<CollectionResponseDto> {
  const entity = await this.collectionValidationService.getValidatedCollection(externalId);
  return this.convertCollectionToResponse(entity);
}


// ✗ Wrong — guard calls DAO directly for existence check
async canActivate(context: ExecutionContext): Promise<boolean> {
  const externalId = request.params.id;
  const entity = await this.collectionDao.findOneByExternalId(externalId);
  if (!entity) throw new NotFoundException(...);
  request.collection = entity;
  return true;
}
// ✓ Correct — guard delegates to validation service
async canActivate(context: ExecutionContext): Promise<boolean> {
  request.collection =
    await this.collectionValidationService.getValidatedCollection(externalId);
  return true;
}


// ✗ Wrong — validation service calls main service
@Injectable()
export class CollectionValidationService {
  constructor(
    private readonly collectionsService: CollectionsService, // circular
  ) {}
}
// ✓ Correct — validation service only injects DAO (and other validation services)
@Injectable()
export class CollectionValidationService {
  constructor(
    private readonly collectionDao: CollectionDao,
  ) {}
}
```
