# Entity Reference

Entities are plain Sequelize model classes. They represent a single database table — nothing more. No business logic, no computed properties, no methods beyond what `sequelize-typescript` provides through `Model`. The entity's job is to describe the schema accurately so the DAO can query it correctly.

> These conventions assume `sequelize-typescript` on Postgres. If the project uses another ORM (TypeORM, Prisma, Mongoose), keep the layering rules here (no methods, no scopes, no validation in the entity) and use that ORM's own API, following the project's existing entities.

---

## Anatomy of an entity

```typescript
import {
  AllowNull,
  AutoIncrement,
  BelongsTo,
  Column,
  CreatedAt,
  DataType,
  Default,
  DeletedAt,
  ForeignKey,
  HasMany,
  Model,
  PrimaryKey,
  Table,
  UpdatedAt,
} from 'sequelize-typescript';

@Table({
  tableName: 'collection',
  paranoid: true,
  timestamps: true,
  underscored: true,
})
export class CollectionEntity extends Model {
  @PrimaryKey
  @AutoIncrement
  @Column(DataType.BIGINT)
  id: number;

  @AllowNull(false)
  @Default(DataType.UUIDV4)
  @Column(DataType.UUID)
  externalId: string;

  @AllowNull(false)
  @Column(DataType.STRING)
  name: string;

  @AllowNull(false)
  @Column(DataType.ENUM(...Object.values(CollectionStatus)))
  status: CollectionStatus;

  @AllowNull(true)
  @Column(DataType.INTEGER)
  maxItems: number | null;

  @AllowNull(false)
  @Column(DataType.STRING)
  updatedBy: string;

  @ForeignKey(() => OrganisationEntity)
  @AllowNull(false)
  @Column(DataType.BIGINT)
  organisationId: number;

  @BelongsTo(() => OrganisationEntity)
  organisation: OrganisationEntity;

  @HasMany(() => CollectionItemEntity)
  items: CollectionItemEntity[];

  @CreatedAt
  createdAt: Date;

  @UpdatedAt
  updatedAt: Date;

  @DeletedAt
  deletedAt: Date | null;
}
```

---

## Table decorator

Every entity uses all four options:

```typescript
@Table({
  tableName: 'collection',   // explicit, singular — see naming rules below
  paranoid: true,               // soft deletes — always on
  timestamps: true,             // createdAt / updatedAt — always on
  underscored: true,            // all JS camelCase properties map to snake_case DB columns
})
```

**`underscored: true`** applies to every column Sequelize manages — regular columns, foreign keys, and the timestamp columns (`createdAt` → `created_at`, `updatedAt` → `updated_at`, `deletedAt` → `deleted_at`). You never need to set `field: 'snake_case_name'` manually.

**`paranoid: true`** means Sequelize sets `deleted_at` instead of issuing a `DELETE`. Rows are excluded from all queries automatically unless explicitly requested. This is a project-wide convention — no table opts out.

**`tableName`** is always explicit. Singular by default; plural only when the domain concept is inherently plural (e.g. a table that only ever holds a collection with no singular identity). When in doubt, use singular.

---

## Primary key

Every entity has a BIGINT primary key, auto-incremented by the database:

```typescript
@PrimaryKey
@AutoIncrement
@Column(DataType.BIGINT)
id: number;
```

`@AutoIncrement` tells Sequelize not to set the value on insert — the database generates it. The value is returned after insert via `returning: true` on the DAO call.

The numeric `id` is internal. Anything exposed in a URL or response uses `externalId`, a UUID generated on insert — routes take `:id` as that UUID, and DAOs look it up with `findOneByExternalId`. Internal numeric ids never leave the service.

---

## Standard columns every entity has

These appear on every entity, in this order, at the bottom of the class:

```typescript
@CreatedAt
createdAt: Date;

@UpdatedAt
updatedAt: Date;

@DeletedAt
deletedAt: Date | null;
```

`underscored: true` on the table handles the DB column name mapping (`created_at`, `updated_at`, `deleted_at`) — no `field` option needed on these. `deletedAt` is typed `Date | null` — it is `null` on live rows and a timestamp on soft-deleted rows.

---

## The `updatedBy` column

Every entity has an `updatedBy` column:

```typescript
@AllowNull(false)
@Column(DataType.STRING)
updatedBy: string;
```

It is always `AllowNull(false)`. The DAO sets it on every update — it is never optional, never defaulted. What value goes in it (user ID, service name, etc.) is a caller concern, not an entity concern.

`underscored: true` maps this to `updated_by` in the database automatically.

---

## Column declarations

### Nullability

Always declare `@AllowNull` explicitly — never rely on the default:

```typescript
@AllowNull(false)   // required field
@AllowNull(true)    // optional field
```

The TypeScript type mirrors the nullability: `string` for non-null, `string | null` for nullable.

### DataTypes

Use `DataType.*` constants — never raw strings. Common types for Postgres:

| Intent                 | DataType                   |
| ---------------------- | -------------------------- |
| Auto-increment PK / FK | `DataType.BIGINT`          |
| Public identifier      | `DataType.UUID`            |
| Short text             | `DataType.STRING`          |
| Long text              | `DataType.TEXT`            |
| Integer                | `DataType.INTEGER`         |
| Decimal                | `DataType.DECIMAL`         |
| Boolean                | `DataType.BOOLEAN`         |
| Timestamp              | `DataType.DATE`            |
| JSON object            | `DataType.JSONB`           |
| Enum                   | `DataType.ENUM(...values)` |

For enums, define the TypeScript enum separately in the module and reference it in the column:

```typescript
export enum CollectionStatus {
  Draft = 'draft',
  Published = 'published',
  Archived = 'archived',
}

@AllowNull(false)
@Column(DataType.ENUM(...Object.values(CollectionStatus)))
status: CollectionStatus;
```

---

## Associations

### Foreign key column

The FK column and the association decorator are always declared together, in this order:

```typescript
@ForeignKey(() => OrganisationEntity)
@AllowNull(false)
@Column(DataType.BIGINT)
organisationId: number;

@BelongsTo(() => OrganisationEntity)
organisation: OrganisationEntity;
```

The FK column type is `DataType.BIGINT` typed as `number` — matching the PK of the referenced entity. `underscored: true` maps `organisationId` to `organisation_id` in the database automatically.

The association property (`organisation`) is `undefined` at runtime unless explicitly included in a query with `include`. The DAO controls whether associations are loaded.

### `HasMany`

```typescript
@HasMany(() => CollectionItemEntity)
items: CollectionItemEntity[];
```

Same rule — `undefined` unless included. The entity declares the relationship exists; the DAO decides when to load it.

### No eager loading defaults

Entities never configure `defaultScope` or named scopes. The DAO handles all query construction inline. Scopes create hidden query behaviour that makes it hard to reason about what a DAO call actually fetches.

---

## What does not belong in an entity

**No methods.** Any logic that operates on entity data belongs in the service or DAO.

**No computed getters.** Derive values in the service during mapping to the response DTO.

**No scopes.** All query options are inline in the DAO.

**No validation.** Sequelize model-level validators are not used. Validation happens in request DTOs via `class-validator` before data ever reaches the service or DAO.

---

## Naming and file location

| Thing           | Convention                                                      |
| --------------- | --------------------------------------------------------------- |
| Class name      | `CollectionEntity`                                           |
| File name       | `collection.entity.ts`                                       |
| File location   | `src/<module>/collection.entity.ts`                          |
| Table name      | `collection` — singular by default, explicit always          |
| DB column names | snake_case — handled by `underscored: true`, never set manually |
