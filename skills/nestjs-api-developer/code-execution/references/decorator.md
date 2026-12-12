# Decorator Reference

Decorators in this project fall into two categories: built-in NestJS decorators used according to project conventions, and custom decorators that encode project-specific behaviour. This file covers both.

---

## Built-in param decorators

These are the standard decorators used inside controller method signatures.

| Decorator         | Type                          | When to use                             |
| ----------------- | ----------------------------- | --------------------------------------- |
| `@Param('id')`    | `string`                      | Single route param                      |
| `@Body()`         | request DTO class             | Full request body                       |
| `@Query('key')`   | `string`                      | Single query param                      |
| `@Query()`        | query DTO class               | Multiple query params as a typed object |
| `@Req()`          | `Request` or enriched request | When you need the full request object   |
| `@Headers('key')` | `string`                      | Single request header                   |

Use `@Param('id')` over `@Param()` — always extract the specific param by name rather than receiving the whole params object. Same for `@Query('key')` when only one param is needed.

Use `@Req()` with an enriched request type when a guard has attached an entity to the request. Use plain `Request` from express when no guard enrichment is present.

---

## Custom decorators — project-specific

### @Operation

**Import**: `import { Operation } from 'src/common/decorators/operation.decorator'` (verify actual path before importing)

Marks a route's access tier. Consumed by a global guard to determine authentication requirements. Applied on every controller method that has an access requirement.

```typescript
@Get(':id')
@Operation('protected')   // immediately after the HTTP verb decorator
@UseGuards(CollectionGuard)
@RequireCollectionAction(Action.Read)
async getCollection(...) {}
```

Common values:

| Value         | Meaning                     |
| ------------- | --------------------------- |
| `'protected'` | Requires authenticated user |
| `'public'`    | No authentication required  |

Check the `Operation` decorator definition for the full enum — do not assume values.

### @RequireCollectionAction (and module equivalents)

Attaches a required CASL action to the route metadata. Consumed by the module's guard via `Reflector`. Only add this when the route has a resource-specific guard that reads this metadata — without the guard, the decorator does nothing.

```typescript
@Patch(':id')
@Operation('protected')
@UseGuards(CollectionGuard)
@RequireCollectionAction(Action.Update)  // after @UseGuards, before method signature
async update(...) {}
```

Action values: import `Action` from the module's action enum. Common values: `Action.Read`, `Action.Create`, `Action.Update`, `Action.Delete`. Check the module's existing enum — do not assume values.

Each module with a resource guard has its own action decorator (`RequireCollectionAction`, `RequireOrganisationAction`, etc.). They all follow the same pattern — only the metadata key and the action enum differ.

---

## Writing custom decorators

### SetMetadata decorator

The pattern used by `@Operation` and `@RequireCollectionAction`. Stores a value on the route handler's metadata for a guard or interceptor to read via `Reflector`.

```typescript
import { SetMetadata } from '@nestjs/common';

export const COLLECTION_ACTION_KEY = 'collectionAction';

export const RequireCollectionAction = (action: Action) => SetMetadata(COLLECTION_ACTION_KEY, action);
```

Always export the key constant alongside the decorator — guards import and use it directly.

### Param decorator

Used when you want to extract something specific from the request and inject it directly into a handler param, rather than receiving the full `@Req()` object and drilling into it.

```typescript
import { createParamDecorator, ExecutionContext } from '@nestjs/common';
import { Request } from 'express';

export const Requester = createParamDecorator((_data: unknown, context: ExecutionContext) => {
  const request = context.switchToHttp().getRequest<Request>();
  return request.requester;
});
```

Applied in the controller:

```typescript
async getCollection(@Requester() requester: RequesterDto) { ... }
```

Use a param decorator when the same field is extracted from the request in multiple places. If it's only used once, `@Req() request: EnrichedRequest` is simpler.

### Decorator composition

When the same combination of decorators is repeated across multiple routes, compose them into a single decorator:

```typescript
import { applyDecorators, UseGuards } from '@nestjs/common';

export const ProtectedCollectionRoute = (action: Action) =>
  applyDecorators(Operation('protected'), UseGuards(CollectionGuard), RequireCollectionAction(action));
```

Applied as a single decorator:

```typescript
@Patch(':id')
@ProtectedCollectionRoute(Action.Update)
async update(...) {}
```

Only compose decorators that always appear together. If the combination varies by route, keep them separate.

---

## Enriched request types

When a guard fetches a resource and attaches it to the request, use the module's enriched request interface instead of plain `Request`:

```typescript
async update(
  @Req() request: CollectionRequest,
  @Body() dto: UpdateCollectionRequestDto,
): Promise<CollectionResponseDto>
```

The enriched type lives at `src/<module>/dto/request/guard-requests.ts`. See `guard.md` for how it is defined.

Use plain `Request` when no resource guard is present on the route.

---

## Decorator stack — complete method example

```typescript
// ── Swagger documentation ─────────────────────────────
@ApiOperation({ summary: 'Update an collection' })
@ApiParam({ name: 'id', description: 'Collection ID' })
@ApiResponse({ status: 200, type: CollectionResponseDto })
@ApiResponse({ status: 403, description: 'Forbidden' })
@ApiResponse({ status: 404, description: 'Not found' })

// ── HTTP verb + access + guards ───────────────────────
@Patch(':id')
@HttpCode(200)
@Operation('protected')
@UseGuards(CollectionGuard)
@RequireCollectionAction(Action.Update)

// ── Method signature ──────────────────────────────────
async update(
  @Req() request: CollectionRequest,
  @Body() dto: UpdateCollectionRequestDto,
): Promise<CollectionResponseDto>
```

See `controller.md` for the full decorator ordering rules.

---

## When to skip custom decorators

- `@Operation` — skip only if the route uses a different auth mechanism (confirm with the plan)
- `@UseGuards` + `@RequireAction` — skip if the route does not require resource-level authorisation (e.g. list endpoints that only require authentication)
- Enriched request type — skip if no resource guard is present on the method

Never add decorators speculatively. Only add what the plan specifies or what existing routes of the same type in the project already use.
