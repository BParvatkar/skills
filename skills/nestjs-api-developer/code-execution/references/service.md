# Service Reference

Services contain all business logic. They receive inputs from controllers
(already-validated DTOs and enriched request objects), delegate all database
calls to the DAO, and return mapped response DTOs. Nothing else belongs here.

---

## File location and naming

```
src/modules/<module>/<module>.service.ts
```

Class name: `<ModuleName>Service`
Export: named, not default.

---

## Injectable pattern

```typescript
@Injectable()
export class CollectionsService {
  constructor(
    private readonly collectionDao: CollectionDao,
    private readonly collectionValidationService: CollectionValidationService, // only if the module has one
  ) {}
}
```

- `@Injectable()` always on the class
- `private readonly` on every injected dependency
- Inject the DAO, never the Sequelize model directly — the DAO is the only
  layer that touches the model
- Inject the module's validation service when the service needs existence or
  rule checks (see `references/validation-service.md`)
- Inject other modules' services only when the plan explicitly requires it,
  and only if that module is listed in the current module's imports

---

## Method naming

Use HTTP verb naming — methods are named from the caller's perspective,
not the database perspective:

| Operation                | Service method name    |
| ------------------------ | ---------------------- |
| List resources           | `getAllCollections`    |
| Get single (pre-fetched) | `getCollection`        |
| Get single (fetch by ID) | `getCollection`        |
| Create                   | `createCollection`     |
| Update                   | `updateCollection`     |
| Delete                   | `deleteCollection`     |

DAO methods use database-oriented naming (`findAll`, `findOneById`,
`findOneByExternalId`, `create`, `update`, `delete`) — those are internal to
the DAO layer and follow their own convention.

---

## Method patterns

### getAllCollections

```typescript
async getAllCollections(
  query: GetCollectionsQueryRequestDto,
): Promise<CollectionResponseDto[]> {
  const entities = await this.collectionDao.findAll(query);
  return this.convertCollectionsToResponse(entities);
}
```

- Delegate filtering, pagination, and ordering to the DAO via the query DTO
- Never build `where` clauses or Sequelize options inside the service
- Return type is always the response DTO array, never the raw entity array

### getCollection — when resource guard has pre-fetched

When the entity is already available (passed from the controller via enriched
request), no DAO call is needed — map directly:

```typescript
async getCollection(
  collection: CollectionEntity,
): Promise<CollectionResponseDto> {
  return this.convertCollectionToResponse(collection);
}
```

### getCollection — when service must fetch

When there is no resource guard, delegate the existence check to the
validation service. It fetches, throws if not found, and returns the entity
so the service does not need a second DAO call.

```typescript
async getCollection(externalId: string): Promise<CollectionResponseDto> {
  const entity =
    await this.collectionValidationService.getValidatedCollection(externalId);
  return this.convertCollectionToResponse(entity);
}
```

- Never null-check in the service — that belongs in the validation service
- Never call the DAO directly for existence — use `getValidated<Entity>`

### createCollection

```typescript
async createCollection(
  requester: RequesterDto,
  dto: CreateCollectionRequestDto,
): Promise<CollectionResponseDto> {
  // Throws ConflictException if the name is taken
  await this.collectionValidationService.validateNameAvailable(
    dto.name,
    dto.privacyType,
    requester.id,
  );

  const entity = await this.collectionDao.create(dto, requester.id);
  return this.convertCollectionToResponse(entity);
}
```

- Business rule checks before the write — throw early, never after
- When the DAO input shape differs from the request DTO, use an internal DTO
  (see Internal DTOs below)
- Never pass the raw request DTO to the DAO if it contains fields that should
  be computed rather than trusted from the request

### updateCollection — when resource guard has pre-fetched

```typescript
async updateCollection(
  requester: RequesterDto,
  collection: CollectionEntity,
  dto: UpdateCollectionRequestDto,
): Promise<CollectionResponseDto> {
  if (collection.status === CollectionStatus.Archived) {
    throw new ForbiddenException(
      CollectionErrors.FORBIDDEN_UPDATE_ARCHIVED_COLLECTION,
    );
  }

  const updated = await this.collectionDao.update(collection.id, dto, requester.id);
  return this.convertCollectionToResponse(updated);
}
```

- Business rule checks on the entity happen before the DAO update call
- The DAO update returns the updated entity — do not re-fetch separately

### deleteCollection — when resource guard has pre-fetched

```typescript
async deleteCollection(collection: CollectionEntity): Promise<void> {
  if (collection.status !== CollectionStatus.Draft) {
    throw new ConflictException(
      CollectionErrors.CONFLICT_ONLY_DRAFT_CAN_BE_DELETED,
    );
  }

  await this.collectionDao.delete(collection.id);
}
```

- Return type is always `Promise<void>` for delete operations
- Business rule checks before the DAO call — never after
- No mapping needed — nothing is returned

---

## Mapping methods

Every service that returns a response DTO has two private mapping methods.

```typescript
private convertCollectionToResponse(
  entity: CollectionEntity,
): CollectionResponseDto {
  return {
    id: entity.externalId, // the public UUID — the numeric PK never leaves the service
    name: entity.name,
    status: entity.status,
    createdAt: entity.createdAt,
    updatedAt: entity.updatedAt,
  };
}

private convertCollectionsToResponse(
  entities: CollectionEntity[],
): CollectionResponseDto[] {
  return entities.map((entity) => this.convertCollectionToResponse(entity));
}
```

**Rules:**

- Both methods are always `private`
- Naming: `convert<EntityName>ToResponse` and `convert<EntityName>sToResponse`
- The plural method always delegates to the singular via `.map()` — never
  duplicates the mapping logic inline
- Map only fields that exist on the response DTO — never spread the entity
- Place both methods at the bottom of the class, after all public methods

---

## Internal DTOs

When data passed between two internal service methods needs a shape that is
not a request or response DTO, define it in `dto/<descriptive-name>.dto.ts`
at the root of the `dto/` folder.

```
dto/
├── collection-creation-record.dto.ts  ← internal shape, not exported outside module
├── request/
└── response/
```

```typescript
// dto/collection-creation-record.dto.ts
export interface CollectionCreationRecord {
  name: string;
  slug: string; // ← computed from name, not taken from the request
  userId: string; // ← from authenticated user, not from the request
  privacyType: PrivacyType;
}
```

**Rules:**

- Name describes the _data shape_, not the module — no module name prefix
- Use `interface` or `type`, not a class — no class-validator decorators needed
  since these are never deserialized from HTTP input
- Never export internal DTOs outside the module
- If the shape passed between methods is identical to an existing request DTO,
  skip the internal DTO and pass the request DTO directly

---

## Error throwing

Always use the module's error constants from `<module>.errors.ts`.
See `references/exceptions.md` for the full pattern.

```typescript
// ✓ Correct
throw new ForbiddenException(CollectionErrors.FORBIDDEN_ACCESS_COLLECTION);

// ✗ Wrong — message inlined at throw site
throw new ForbiddenException('You are not allowed to access this collection');
```

Throw as early as possible in the method — before any DAO calls if the entity
state already tells you the operation will fail.

---

## What services must not do

- Never import from `@nestjs/common`'s HTTP layer (`@Req`, `@Res`, `Response`)
  — services are HTTP-agnostic
- Never add Swagger decorators — those belong on the controller
- Never call Sequelize model methods directly — all DB access goes through the DAO
- Never re-fetch an entity the controller already passed in via enriched request
- Never return a raw entity from a public method — always convert first
- Never catch and re-throw the same exception type — let exceptions propagate

---

## Common mistakes

```typescript
// ✗ Wrong — service injects Sequelize model directly
constructor(
  @InjectModel(CollectionEntity)
  private readonly collectionModel: typeof CollectionEntity,
)
// ✓ Correct — service injects DAO
constructor(
  private readonly collectionDao: CollectionDao,
)


// ✗ Wrong — generic verb naming
async findAll(query: GetCollectionsQueryRequestDto) { ... }
async update(requester: RequesterDto, collection: CollectionEntity, dto: UpdateCollectionRequestDto) { ... }
// ✓ Correct — HTTP verb naming
async getAllCollections(query: GetCollectionsQueryRequestDto) { ... }
async updateCollection(requester: RequesterDto, collection: CollectionEntity, dto: UpdateCollectionRequestDto) { ... }


// ✗ Wrong — business logic check after the DAO call
async deleteCollection(collection: CollectionEntity): Promise<void> {
  await this.collectionDao.delete(collection.id);
  if (collection.status !== CollectionStatus.Draft) {
    throw new ConflictException(CollectionErrors.CONFLICT_ONLY_DRAFT_CAN_BE_DELETED);
  }
}
// ✓ Correct — check first, then act
async deleteCollection(collection: CollectionEntity): Promise<void> {
  if (collection.status !== CollectionStatus.Draft) {
    throw new ConflictException(CollectionErrors.CONFLICT_ONLY_DRAFT_CAN_BE_DELETED);
  }
  await this.collectionDao.delete(collection.id);
}


// ✗ Wrong — plural mapping method duplicates logic
private convertCollectionsToResponse(entities: CollectionEntity[]) {
  return entities.map((e) => ({ id: e.externalId, name: e.name }));
}
// ✓ Correct — delegates to singular method
private convertCollectionsToResponse(
  entities: CollectionEntity[],
): CollectionResponseDto[] {
  return entities.map((entity) => this.convertCollectionToResponse(entity));
}


// ✗ Wrong — re-fetches entity that was already passed in
async updateCollection(
  requester: RequesterDto,
  collection: CollectionEntity,
  dto: UpdateCollectionRequestDto,
): Promise<CollectionResponseDto> {
  const existing = await this.collectionDao.findOneById(collection.id);
  const updated = await this.collectionDao.update(existing.id, dto, requester.id);
  return this.convertCollectionToResponse(updated);
}
// ✓ Correct — use what was passed in
async updateCollection(
  requester: RequesterDto,
  collection: CollectionEntity,
  dto: UpdateCollectionRequestDto,
): Promise<CollectionResponseDto> {
  const updated = await this.collectionDao.update(collection.id, dto, requester.id);
  return this.convertCollectionToResponse(updated);
}
```
