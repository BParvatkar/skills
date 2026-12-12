# Pipe Reference

Pipes run after guards and before the handler. They either transform an incoming value into the shape the handler expects, or validate it and throw if it doesn't meet requirements. This project uses pipes in two ways: a global `ValidationPipe` for DTO validation, and targeted pipes (built-in or custom) for param transformation.

---

## Global ValidationPipe

Registered once in `main.ts`. Applies to every route automatically — no per-route setup needed.

```typescript
app.useGlobalPipes(
  new ValidationPipe({
    whitelist: true, // strip properties not declared in the DTO
    forbidNonWhitelisted: true, // throw if unknown properties are sent
    transform: true, // transform plain objects into DTO class instances
  }),
);
```

`transform: true` is what makes `@Type()` in request DTOs work — without it, nested objects are never instantiated as class instances and `@ValidateNested()` has nothing to recurse into.

`whitelist: true` means any property not decorated with `@ApiProperty` + a validator in the request DTO is silently stripped before the handler receives it. `forbidNonWhitelisted: true` goes further and throws a `400` instead of stripping — use whichever fits the API contract.

---

## Built-in pipes for param transformation

Route params and query strings arrive as strings. When the handler needs a different type, use a built-in pipe at the param level:

```typescript
// string '123' → number 123
@Get(':id')
getCollection(@Param('id', ParseIntPipe) id: number) { ... }

// string 'active' → CollectionStatus enum, throws 400 on invalid value
@Get()
listByStatus(@Query('status', new ParseEnumPipe(CollectionStatus)) status: CollectionStatus) { ... }
```

Common built-ins:

| Pipe               | Transforms                                          |
| ------------------ | --------------------------------------------------- |
| `ParseIntPipe`     | `string` → `number` (integer)                       |
| `ParseFloatPipe`   | `string` → `number` (float)                         |
| `ParseBoolPipe`    | `'true'`/`'false'` → `boolean`                      |
| `ParseUUIDPipe`    | validates UUID format, passes string through        |
| `ParseEnumPipe`    | `string` → typed enum value, throws on invalid      |
| `DefaultValuePipe` | substitutes a default when the value is `undefined` |

Use built-ins when they cover the case. Write a custom pipe when they don't.

Whether to use `ParseIntPipe` on an `:id` param depends on context — if a guard has already fetched and attached the entity to the request, the handler doesn't need the raw id at all and the pipe is redundant.

---

## Custom pipes

Write a custom pipe when the transformation or validation is specific enough that no built-in covers it cleanly.

```typescript
import { BadRequestException, Injectable, PipeTransform } from '@nestjs/common';

@Injectable()
export class CommaSeparatedArrayPipe implements PipeTransform<string, string[]> {
  transform(value: string): string[] {
    if (!value) return [];
    return value
      .split(',')
      .map((v) => v.trim())
      .filter(Boolean);
  }
}
```

Applied inline:

```typescript
@Get()
listCollections(
  @Query('tags', CommaSeparatedArrayPipe) tags: string[],
) { ... }
```

Or via `@UsePipes()` when it applies broadly across a method or controller:

```typescript
@Post()
@UsePipes(new TrimStringsPipe())
createCollection(@Body() dto: CreateCollectionRequestDto) { ... }
```

Use whichever application method fits the scope — inline for a single param, `@UsePipes()` when the pipe applies across the whole method or controller.

---

## What pipes are not for

**Business rule validation** — checking whether an collection is in a valid state for an action belongs in `ValidationService`, not a pipe. Pipes transform or structurally validate — they don't load entities or apply domain rules.

**Auth or permission checks** — that is a guard's job.

**Response shaping** — pipes only run on incoming data. Transforming outgoing responses is an interceptor's job.

---

## Naming and file location

| Thing                | Convention                       |
| -------------------- | -------------------------------- |
| Class name           | `CommaSeparatedArrayPipe`        |
| File name            | `comma-separated-array.pipe.ts`  |
| Module-specific pipe | `src/<module>/pipes/<n>.pipe.ts` |
| Shared pipe          | `src/common/pipes/<n>.pipe.ts`   |
