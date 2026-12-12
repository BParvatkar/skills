# Controller Reference

Controllers are thin routing layers. They receive a request, delegate to the
service, and return the result. No business logic, no direct repository access,
no conditional branching beyond what's needed to shape the response.

---

## File location and naming

```
src/modules/<module>/<module>.controller.ts
```

Class name: `<ModuleName>Controller`
Export: named, not default.

---

## Base path constant

Every controller exports its base path as a named constant. This allows test
files to import the path rather than hardcode it, keeping tests stable when
routes change.

```typescript
export const COLLECTION_BASE_PATH = 'collections';

@ApiTags('Collections')
@Controller(COLLECTION_BASE_PATH)
export class CollectionsController {
```

**Rules:**

- Constant name: `<SCREAMING_SNAKE_MODULE_NAME>_BASE_PATH`
- Always `export const` — never inline the string directly in `@Controller`
- Plural noun, lowercase, hyphenated for multi-word routes (`user-profiles`)
- Declared immediately above the class, no blank line between constant and class

---

## Class-level decorator ordering

```typescript
@ApiTags('<Human Readable Tag>')   // ← always first
@Controller(BASE_PATH)             // ← always second
export class <ModuleName>Controller {
```

No other class-level decorators unless the plan explicitly specifies them.

---

## Method-level decorator ordering

Apply decorators in this exact order every time:

```typescript
// ── 1. API Documentation ─────────────────────────────
@ApiOperation({ summary: '...' })
@ApiParam(...)        // if route has :param
@ApiQuery(...)        // if route accepts query params
@ApiHeader(...)       // if route requires a custom header
@ApiResponse({ status: 2xx, type: ResponseDto })    // success first
@ApiResponse({ status: 400, description: '...' })   // failures after, ascending
@ApiResponse({ status: 403, description: '...' })
@ApiResponse({ status: 404, description: '...' })
@ApiResponse({ status: 409, description: '...' })

// ── 2. HTTP verb ──────────────────────────────────────
@Get() / @Post() / @Patch(':id') / @Delete(':id') / @Put(':id')

// ── 3. Operation + guards (see decorator.md) ─────────
@Operation('protected')
@UseGuards(<ResourceGuard>)
@RequireAction(Action.<Value>)

// ── 4. Method signature ───────────────────────────────
async methodName(
  @Req() request: <EnrichedRequest>,  // if resource guard present
  @Body() dto: <InputDto>,
  @Param('id', ParseUUIDPipe) id: string,
  @Query() query: <QueryDto>,
): Promise<ResponseDto>
```

**Ordering rules:**

- `@ApiResponse` entries: success (2xx) first, then failures in ascending
  status code order
- `@Operation` always immediately after the HTTP verb decorator
- `@UseGuards` always after `@Operation`
- `@RequireAction` always after `@UseGuards`, only when a resource guard is present
- Method params order: `@Req` → `@Body` → `@Param` → `@Query`
- Omit any decorator that does not apply — never add placeholders

---

## Method patterns by HTTP verb

### GET (collection)

```typescript
@ApiOperation({ summary: 'List collections' })
@ApiQuery({ name: 'status', required: false, enum: CollectionStatus })
@ApiResponse({ status: 200, type: [CollectionResponseDto] })
@Get()
@Operation('protected')
async findAll(
  @Query() query: GetCollectionsQueryRequestDto,
): Promise<CollectionResponseDto[]> {
  return this.collectionsService.getAllCollections(query);
}
```

- No `@Param` — collection routes have no ID segment
- Return type is always an array of the response DTO, never a plain array
- No resource guard on collection routes unless the plan explicitly requires it

### GET (single resource)

```typescript
@ApiOperation({ summary: 'Get collection by ID' })
@ApiParam({ name: 'id', description: 'Collection UUID' })
@ApiResponse({ status: 200, type: CollectionResponseDto })
@ApiResponse({ status: 404, description: 'Collection not found' })
@Get(':id')
@Operation('protected')
@UseGuards(CollectionGuard)
@RequireCollectionAction(Action.Read)
async findOne(
  @Req() request: CollectionRequest,
): Promise<CollectionResponseDto> {
  return this.collectionsService.getCollection(request.collection);
}
```

- When a resource guard is present, the resource is already on the request —
  do not also pass `@Param('id')` to the service
- If no resource guard, use `@Param('id', ParseUUIDPipe) id: string` and pass
  the ID to the service

### POST (create)

```typescript
@ApiOperation({ summary: 'Create collection' })
@ApiResponse({ status: 201, type: CollectionResponseDto })
@ApiResponse({ status: 400, description: 'Invalid request body' })
@ApiResponse({ status: 409, description: 'Collection already exists' })
@Post()
@Operation('protected')
@HttpCode(HttpStatus.CREATED)
async create(
  @Req() request: AuthenticatedRequest, // Request & { requester: RequesterDto }
  @Body() dto: CreateCollectionRequestDto,
): Promise<CollectionResponseDto> {
  return this.collectionsService.createCollection(request.requester, dto);
}
```

- `@HttpCode(HttpStatus.CREATED)` — NestJS defaults POST to 200; always
  override to 201 for creation
- `@ApiResponse` status must match `@HttpCode` value

### PATCH (partial update)

```typescript
@ApiOperation({ summary: 'Update collection' })
@ApiParam({ name: 'id', description: 'Collection UUID' })
@ApiResponse({ status: 200, type: CollectionResponseDto })
@ApiResponse({ status: 400, description: 'Empty update body' })
@ApiResponse({ status: 403, description: 'Forbidden' })
@ApiResponse({ status: 404, description: 'Not found' })
@Patch(':id')
@Operation('protected')
@UseGuards(CollectionGuard)
@RequireCollectionAction(Action.Update)
async update(
  @Req() request: CollectionRequest,
  @Body() dto: UpdateCollectionRequestDto,
): Promise<CollectionResponseDto> {
  return this.collectionsService.updateCollection(request.requester, request.collection, dto);
}
```

### DELETE

```typescript
@ApiOperation({ summary: 'Delete collection' })
@ApiParam({ name: 'id', description: 'Collection UUID' })
@ApiResponse({ status: 204, description: 'Deleted' })
@ApiResponse({ status: 403, description: 'Forbidden' })
@ApiResponse({ status: 404, description: 'Not found' })
@Delete(':id')
@Operation('protected')
@UseGuards(CollectionGuard)
@RequireCollectionAction(Action.Delete)
@HttpCode(HttpStatus.NO_CONTENT)
async remove(
  @Req() request: CollectionRequest,
): Promise<void> {
  return this.collectionsService.deleteCollection(request.collection);
}
```

- `@HttpCode(HttpStatus.NO_CONTENT)` — always 204 for delete, never 200
- Return type is `Promise<void>` — never return the deleted entity

---

## Constructor pattern

```typescript
constructor(
  private readonly collectionsService: CollectionsService,
) {}
```

- `private readonly` always
- One service per controller as the default — multiple services only when the
  plan explicitly lists them
- No direct repository injection into controllers

---

## What controllers must not do

- No `if/else` branching on business conditions — that belongs in the service
- No direct database or repository calls
- No try/catch — exception filters handle errors globally
- No data transformation beyond passing the DTO to the service
- No importing from other modules' internals — only from `src/common` or the
  current module

---

## Common mistakes

```typescript
// ✗ Wrong — base path inlined in decorator
@Controller('collections')

// ✓ Correct — constant exported for test reuse
export const COLLECTION_BASE_PATH = 'collections';
@Controller(COLLECTION_BASE_PATH)


// ✗ Wrong — POST returning 200 (NestJS default)
@Post()
async create(...): Promise<CollectionResponseDto>

// ✓ Correct — POST explicitly returns 201
@Post()
@HttpCode(HttpStatus.CREATED)
async create(...): Promise<CollectionResponseDto>


// ✗ Wrong — resource fetched again in service when guard already attached it
async findOne(@Param('id') id: string): Promise<CollectionResponseDto> {
  return this.collectionsService.getCollection(id);  // service re-fetches
}

// ✓ Correct — pass the already-fetched resource from the request
async findOne(@Req() request: CollectionRequest): Promise<CollectionResponseDto> {
  return this.collectionsService.getCollection(request.collection);
}


// ✗ Wrong — business logic in controller
async update(@Body() dto, @Param('id') id) {
  if (!dto || Object.keys(dto).length === 0) {
    throw new BadRequestException('Body cannot be empty');
  }
  return this.collectionsService.updateCollection(id, dto);
}

// ✓ Correct — delegate entirely, service and DTO validation handle the rest
async update(
  @Req() request: CollectionRequest,
  @Body() dto: UpdateCollectionRequestDto,
): Promise<CollectionResponseDto> {
  return this.collectionsService.updateCollection(request.requester, request.collection, dto);
}
```
