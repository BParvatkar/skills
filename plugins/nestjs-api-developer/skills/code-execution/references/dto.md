# DTO Reference

DTOs (Data Transfer Objects) are the boundary layer of each module — they define what comes in, what goes out, and what moves internally between layers. This reference covers all three kinds and the rules that apply to each.

---

## Three kinds of DTOs

| Kind         | File location                                       | Shape                 | Purpose                                  |
| ------------ | --------------------------------------------------- | --------------------- | ---------------------------------------- |
| Request DTO  | `dto/request/<n>.request.dto.ts`                    | `class`               | Incoming payloads — validated at runtime |
| Response DTO | `dto/response/<n>.response.dto.ts`                  | `class`               | Outgoing payloads — documented only      |
| Internal DTO | `dto/<descriptive-name>.dto.ts` or `dto/<folder>/…` | `interface` or `type` | Cross-layer contracts inside the module  |

---

## Request DTOs

Request DTOs are classes. Always. `class-validator` and `class-transformer` require a class to do their job — interfaces and types are erased at compile time and carry no runtime metadata.

### Decorators required on every property

```typescript
import { ApiProperty } from '@nestjs/swagger';
import { IsString, IsUUID, IsOptional, IsInt, Min } from 'class-validator';

export class CreateCollectionRequestDto {
  @ApiProperty({ description: 'Display name of the collection' })
  @IsString()
  name: string;

  @ApiProperty({ required: false })
  @IsOptional()
  @IsInt()
  @Min(0)
  maxItems?: number;
}
```

`@ApiProperty()` is always first. All class-validator decorators follow it. TypeScript type annotation is last. This ordering is a hard convention — keep it consistent so the decorator stack is scannable at a glance.

### Partial updates

Use `PartialType` from `@nestjs/swagger` — not from `@nestjs/mapped-types`. The swagger variant preserves `@ApiProperty` metadata for documentation, which the mapped-types version does not.

```typescript
import { PartialType } from '@nestjs/swagger';
import { CreateCollectionRequestDto } from './create-collection.request.dto';

export class UpdateCollectionRequestDto extends PartialType(CreateCollectionRequestDto) {}
```

This gives you all properties as optional with zero duplication. No need to re-declare fields or re-apply decorators — they are inherited.

### Nested objects in request DTOs

When a request body contains a nested object, **always validate it**. Leaving a nested field as a plain typed property without validation means `class-validator` treats the nested object as opaque — inner fields are never checked, and invalid data silently passes through `ValidationPipe`.

Two decorators are required together:

```typescript
import { ApiProperty } from '@nestjs/swagger';
import { ValidateNested } from 'class-validator';
import { Type } from 'class-transformer';

export class CreateBundleRequestDto {
  @ApiProperty()
  @IsString()
  title: string;

  @ApiProperty({ type: () => CollectionDetailsDto })
  @ValidateNested()
  @Type(() => CollectionDetailsDto)
  collection: CollectionDetailsDto;
}
```

`@ValidateNested()` tells the validator to recurse into the object. `@Type(() => NestedDto)` tells `class-transformer` to deserialise the raw JSON into an instance of that class — without this, the nested value is a plain object and `@ValidateNested()` has nothing to recurse into.

The nested class itself must be a proper request DTO with its own `@ApiProperty` and `class-validator` decorators:

```typescript
export class CollectionDetailsDto {
  @ApiProperty()
  @IsUUID()
  id: string;

  @ApiProperty({ required: false })
  @IsOptional()
  @IsString()
  note?: string;
}
```

For arrays of nested objects:

```typescript
@ApiProperty({ type: () => [CollectionDetailsDto] })
@IsArray()
@ValidateNested({ each: true })
@Type(() => CollectionDetailsDto)
collections: CollectionDetailsDto[];
```

Whether to nest or flatten is a developer decision based on what the payload semantically represents. This reference does not prescribe one over the other — it only prescribes that if you nest, you validate properly.

### What never appears in request DTOs

- `@Expose()`, `@Exclude()`, `@Transform()` — no magic. Data comes in, gets validated, and is used as-is by the service. If a field needs to be computed or derived, the service does it.
- Manual re-declarations of inherited fields from `PartialType` — redundant and will drift.
- Business logic or defaults — those belong in the service.

---

## Response DTOs

Response DTOs are classes. The reason is documentation consistency — `@ApiProperty` only works as Swagger intends it when applied to a class. Using an interface means losing Swagger schema generation entirely.

### Decorators on every property

`@ApiProperty()` only. No `class-validator` decorators — the response is constructed by your code, not received from an untrusted source, so there is nothing to validate.

```typescript
import { ApiProperty } from '@nestjs/swagger';

export class CollectionResponseDto {
  @ApiProperty()
  id: string;

  @ApiProperty()
  name: string;

  @ApiProperty({ required: false, nullable: true })
  maxItems: number | null;

  @ApiProperty()
  createdAt: Date;

  @ApiProperty()
  updatedAt: Date;
}
```

### Nested objects in response DTOs

When a response includes a nested object, type the property with the nested DTO class and document it:

```typescript
@ApiProperty({ type: () => CollectionResponseDto })
collection: CollectionResponseDto;
```

No `@Type()`, no `@ValidateNested()` — neither is needed on output. Your code builds the object; you control the shape. Whether to include nested objects or flatten them into the parent is a developer decision.

### Mapping entities to response DTOs

Response DTOs are never constructed ad-hoc inline. Mapping happens via dedicated converter functions in the service — one for single entities, one for arrays:

```typescript
private convertCollectionToResponse(entity: CollectionEntity): CollectionResponseDto {
  return {
    id: entity.id,
    name: entity.name,
    maxItems: entity.maxItems ?? null,
    createdAt: entity.createdAt,
    updatedAt: entity.updatedAt,
  };
}

private convertCollectionsToResponse(entities: CollectionEntity[]): CollectionResponseDto[] {
  return entities.map((e) => this.convertCollectionToResponse(e));
}
```

These converters are private methods on the service — not exported, not reused across modules. Each module is responsible for its own mapping.

---

## Internal DTOs

Internal DTOs are `interface` or `type` — not classes. They exist purely as TypeScript contracts between layers within a module. They have no decorators, no runtime presence, and no Swagger involvement.

### File location and naming

```
src/<module>/dto/<descriptive-name>.dto.ts  (or dto/<folder>/<descriptive-name>.dto.ts)
```

The name should describe what the DTO carries, not which layer it moves between:

```
src/collection/dto/collection-filter.dto.ts     ✓
src/collection/dto/dao-to-service-params.dto.ts    ✗  (describes movement, not content)
```

### Shape

```typescript
export interface CollectionFilterDto {
  status?: CollectionStatus;
  organisationId?: string;
  fromDate?: Date;
}
```

Or with `type` when a union or intersection is more appropriate:

```typescript
export type CollectionLookupDto = {
  id: string;
  organisationId: string;
};
```

### Export rule

Internal DTOs are **never exported outside the module**. They are not added to the module's barrel file (`index.ts`). If another module needs a similar shape, it defines its own — coupling modules through shared internal DTOs creates hidden dependencies.

---

## File naming summary

```
dto/request/create-collection.request.dto.ts
dto/request/update-collection.request.dto.ts
dto/response/collection.response.dto.ts
dto/collection-filter.dto.ts          ← internal, at root or subfolder — developer’s call
```

Suffix pattern: `<subject>.<kind>.dto.ts`. The `.request` and `.response` infixes make the kind of DTO immediately obvious from the filename alone — no need to open the file to know whether validators are expected.
