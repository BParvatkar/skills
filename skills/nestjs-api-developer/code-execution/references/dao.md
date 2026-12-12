# DAO Reference

The DAO (Data Access Object) is the only layer that talks to the database. It
owns all Sequelize queries and returns raw entity instances. It never maps to
DTOs, never throws business exceptions, and never decides what a null result
means — that is the service's responsibility.

---

## File location and naming

```
src/modules/<module>/dao/<module>.dao.ts
```

Class name: `<ModuleName>Dao`
Export: named, not default.

---

## Injectable pattern

```typescript
@Injectable()
export class CollectionDao {
  constructor(
    @InjectModel(CollectionEntity)
    private readonly model: typeof CollectionEntity,
  ) {}
}
```

- `@Injectable()` always
- `@InjectModel(<Entity>)` — inject the Sequelize model, not the repository
- `private readonly model: typeof <Entity>` — always `typeof`, not the instance type
- No other injections — the DAO only needs its model

---

## Return types

DAOs always return raw Sequelize entity instances. Never maps, never DTOs.

| Operation     | Return type                            |
| ------------- | -------------------------------------- |
| Find one      | `Promise<CollectionEntity \| null>` |
| Find many     | `Promise<CollectionEntity[]>`       |
| Create        | `Promise<CollectionEntity>`         |
| Update        | `Promise<CollectionEntity \| null>` |
| Delete (soft) | `Promise<void>`                        |

The caller (service or validation service) decides what to do with `null`.
The DAO never throws a business exception.

---

## Method naming

Database-oriented naming — describes what the query does, not what the
business operation is:

| Query type                   | Method name example                    |
| ---------------------------- | -------------------------------------- |
| Find one by primary key      | `findOneById` (internal numeric id)    |
| Find one by public UUID      | `findOneByExternalId`                  |
| Find one by a specific field | `findOneByName`, `findOneBySlug`       |
| Find one by multiple fields  | `findOne` (with a descriptive param)   |
| Find all with filters        | `findAll`                              |
| Create                       | `create`                               |
| Update by primary key        | `update`                               |
| Delete by primary key        | `delete`                               |

---

## Before creating a new DAO method

Always check whether a method that satisfies the query already exists in the
DAO before writing a new one. If unsure whether an existing method can be
reused or composed, ask the user — do not silently create a near-duplicate.

---

## Query style

Use explicit inline options objects. Never use Sequelize scopes — explicit
queries are more readable and easier to reason about.

```typescript
// ✓ Correct — explicit inline options
findAll(query: GetCollectionsQueryRequestDto): Promise<CollectionEntity[]> {
  return this.model.findAll({
    where: { status: query.status },
    limit: query.limit,
    offset: query.offset,
    order: [['createdAt', 'DESC']],
  });
}

// ✗ Wrong — scopes hide the query logic
findAll(query: GetCollectionsQueryRequestDto): Promise<CollectionEntity[]> {
  return this.model.scope(['active', { method: ['byStatus', query.status] }]).findAll();
}
```

---

## Associations (include / eager loading)

Never assume which associations to include. Each query's `include` list depends
on business context — what the caller needs from the result.

Before writing any DAO method that might need associations, ask the user:
"Does this query need to include any associations (e.g. organisation, items, related
entities)? If so, which ones?"

Add `include` only when confirmed. Never add it speculatively.

```typescript
// Confirmed to include the owning organisation
findOneByExternalId(externalId: string): Promise<CollectionEntity | null> {
  return this.model.findOne({
    where: { externalId },
    include: [{ model: OrganisationEntity, as: 'organisation' }],
  });
}

// No confirmed associations — no include
findOneByName(name: string): Promise<CollectionEntity | null> {
  return this.model.findOne({
    where: { name },
  });
}
```

---

## Soft deletes

Most tables use `paranoid: true` on the model, which means:

- Sequelize automatically adds `WHERE deletedAt IS NULL` to all queries
- `destroy()` sets `deletedAt` instead of deleting the row
- Hard deletes require `{ force: true }` — always ask before using it

```typescript
// Soft delete (default — paranoid: true handles deletedAt)
async delete(id: number): Promise<void> {
  await this.model.destroy({ where: { id } });
}

// Hard delete — only when the plan explicitly requires it
async delete(id: number): Promise<void> {
  await this.model.destroy({ where: { id }, force: true });
}
```

If the table does not use `paranoid: true`, confirm with the user before
writing the delete method.

---

## Create pattern

```typescript
async create(
  dto: CreateCollectionRequestDto,
  updatedBy: string,
): Promise<CollectionEntity> {
  return this.model.create({
    ...dto,
    updatedBy,
  });
}
```

- Spread the DTO, then add server-controlled fields (`updatedBy`, computed fields)
- Never trust the caller to provide `updatedBy` as part of the DTO
- Return type is `Promise<CollectionEntity>` — Sequelize `create` always
  returns the created instance, so `| null` is not needed here

---

## Update pattern

Uses `returning: true` (Postgres) to get the updated row back in one query.

```typescript
async update(
  id: number,
  dto: UpdateCollectionRequestDto,
  updatedBy: string,
): Promise<CollectionEntity | null> {
  const [, [updated] = []] = await this.model.update(
    { ...dto, updatedBy },
    {
      where: { id },
      returning: true,
    },
  );

  return updated ?? null;
}
```

- Always include `updatedBy` as a parameter — tables with an `updatedBy` column
  require it, and most tables have it
- Destructure safely with `= []` default so the array access never throws if
  nothing was updated
- Return `updated ?? null` — the service decides what to do with a null result
- Never re-fetch after update — `returning: true` is the single-query solution

---

## findAll pattern

```typescript
async findAll(
  query: GetCollectionsQueryRequestDto,
): Promise<CollectionEntity[]> {
  return this.model.findAll({
    where: {
      ...(query.status && { status: query.status }),
      ...(query.privacyType && { privacyType: query.privacyType }),
    },
    limit: query.limit,
    offset: query.offset,
    order: [['createdAt', 'DESC']],
  });
}
```

- Spread optional filters conditionally — only include a `where` clause field
  if the query param is present
- Always return `[]` for empty results — Sequelize `findAll` never returns null

---

## What the DAO must not do

- Never throw business exceptions — return `null` and let the service decide
- Never import or reference DTOs from `dto/response/` — only input shapes
  and entity types
- Never call another module's DAO — cross-module data access goes through
  the other module's service
- Never map entity fields to a plain object — return the Sequelize instance as-is
- Never add business logic conditions — if a filter depends on a business rule,
  the service resolves the rule and passes the result as a plain value to the DAO

---

## Validation service — when null decisions live elsewhere

The DAO returns `Entity | null`. When the caller needs to enforce existence,
that logic lives in the `<module>-validation.service.ts`, not in the DAO and
not in the main service.

See `references/validation-service.md` for the full pattern.

---

## Common mistakes

```typescript
// ✗ Wrong — DAO throws a business exception
async findOneById(id: number): Promise<CollectionEntity> {
  const entity = await this.model.findOne({ where: { id } });
  if (!entity) throw new NotFoundException(CollectionErrors.NOT_FOUND_COLLECTION);
  return entity;
}
// ✓ Correct — DAO returns null, caller decides
async findOneById(id: number): Promise<CollectionEntity | null> {
  return this.model.findOne({ where: { id } });
}


// ✗ Wrong — update re-fetches after writing
async update(id: number, dto: UpdateCollectionRequestDto, updatedBy: string) {
  await this.model.update({ ...dto, updatedBy }, { where: { id } });
  return this.model.findOne({ where: { id } }); // unnecessary second query
}
// ✓ Correct — returning: true gets the updated row in one query
async update(
  id: number,
  dto: UpdateCollectionRequestDto,
  updatedBy: string,
): Promise<CollectionEntity | null> {
  const [, [updated] = []] = await this.model.update(
    { ...dto, updatedBy },
    { where: { id }, returning: true },
  );
  return updated ?? null;
}


// ✗ Wrong — update does not include updatedBy
async update(id: number, dto: UpdateCollectionRequestDto) {
  const [, [updated] = []] = await this.model.update(dto, {
    where: { id },
    returning: true,
  });
  return updated ?? null;
}
// ✓ Correct — updatedBy always included
async update(id: number, dto: UpdateCollectionRequestDto, updatedBy: string) {
  const [, [updated] = []] = await this.model.update(
    { ...dto, updatedBy },
    { where: { id }, returning: true },
  );
  return updated ?? null;
}


// ✗ Wrong — scope hides the query logic
findAll(query: GetCollectionsQueryRequestDto) {
  return this.model.scope('active').findAll();
}
// ✓ Correct — explicit inline options
findAll(query: GetCollectionsQueryRequestDto) {
  return this.model.findAll({
    where: { status: query.status },
    limit: query.limit,
    offset: query.offset,
  });
}
```
