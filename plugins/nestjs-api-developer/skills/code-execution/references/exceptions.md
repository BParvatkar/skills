# Exceptions Reference

## The errors file

Each module has an optional `<module>.errors.ts` file. Create it on demand —
only when the task requires throwing errors from that module. Do not create it
preemptively for every new module.

**Location**: `src/modules/<module>/<module>.errors.ts`

---

## File structure

```typescript
/** Stable message strings returned in HTTP error responses for <module> flows. */
export const <ModuleName>Errors = {
  // ── Forbidden (403) ────────────────────────────────────────────────────
  FORBIDDEN_<DESCRIPTION>: '<human readable message>',

  // ── Conflict (409) ─────────────────────────────────────────────────────
  CONFLICT_<DESCRIPTION>: '<human readable message>',

  // ── Bad Request (400) ──────────────────────────────────────────────────
  BAD_REQUEST_<DESCRIPTION>: '<human readable message>',

  // ── Not Found (404) ────────────────────────────────────────────────────
  NOT_FOUND_<DESCRIPTION>: '<human readable message>',
} as const;

/** <Rule this function encodes, one line>. */
export function <camelCase>(<params>): string {
  return `<template string with params>`;
}
```

---

## Rules

**Key naming** — always `<HTTP_STATUS>_<DESCRIPTION>` in SCREAMING_SNAKE_CASE.
The HTTP status prefix makes the throwing pattern self-documenting at the call site.

```typescript
// Good — you know immediately which exception class to pair this with
FORBIDDEN_ACCESS_COLLECTION;
CONFLICT_COLLECTION_WITH_NAME_ALREADY_EXISTS;
BAD_REQUEST_UPDATE_BODY_EMPTY;

// Bad — no status signal, ambiguous
ACCESS_DENIED;
DUPLICATE_NAME;
EMPTY_BODY;
```

**Grouping** — group keys by HTTP status inside the object, with a comment
separator for each group. Order: 400 → 403 → 404 → 409 → 422 → 500.

**`as const`** — always. Ensures string literal types are inferred, not widened
to `string`.

**JSDoc on the const** — describe what flows the error strings cover.
JSDoc on each function — describe the rule it encodes (the _why_, not the _what_).

**Dynamic messages** — when a message needs runtime values, export a standalone
function instead of a key. Never use template literals inside the const object.

```typescript
// Good
export function collectionFieldNotAllowedForRole(field: string): string {
  return `Field not allowed for your role: ${field}`;
}

// Bad — breaks as const type inference, harder to test
export const Errors = {
  FIELD_NOT_ALLOWED: (field: string) => `Field not allowed for your role: ${field}`,
} as const;
```

---

## Throwing pattern

Always pair the key prefix with the matching NestJS exception class:

| Key prefix       | Exception class                |
| ---------------- | ------------------------------ |
| `FORBIDDEN_`     | `ForbiddenException`           |
| `NOT_FOUND_`     | `NotFoundException`            |
| `CONFLICT_`      | `ConflictException`            |
| `BAD_REQUEST_`   | `BadRequestException`          |
| `UNAUTHORIZED_`  | `UnauthorizedException`        |
| `UNPROCESSABLE_` | `UnprocessableEntityException` |

```typescript
// Correct
throw new ForbiddenException(CollectionErrors.FORBIDDEN_ACCESS_COLLECTION);
throw new NotFoundException(InvoiceErrors.NOT_FOUND_INVOICE);
throw new ConflictException(CollectionErrors.CONFLICT_COLLECTION_WITH_NAME_ALREADY_EXISTS);

// For dynamic messages, call the function
throw new BadRequestException(collectionFieldNotAllowedForRole(field));
```

Never inline the message string at the throw site — always reference the constant.

---

## Import pattern

Import the errors object at the top of the file that throws, grouped with
local imports:

```typescript
import { CollectionErrors } from './collection.errors';
```

If the throwing file is in a subdirectory, adjust the relative path accordingly.

---

## When to add to an existing errors file vs create a new one

- Module already has `<module>.errors.ts` → add new keys to the existing object,
  respecting the grouping and ordering rules
- Module has no errors file and the task requires throwing → create it fresh
- Never add one module's errors to another module's errors file

---

## Common mistakes

```typescript
// ✗ Wrong — message inlined at throw site
throw new ForbiddenException('You are not allowed to access this collection');

// ✓ Correct — message from constant
throw new ForbiddenException(CollectionErrors.FORBIDDEN_ACCESS_COLLECTION);

// ✗ Wrong — key has no status prefix
COLLECTION_NOT_FOUND: 'Collection not found',

// ✓ Correct
NOT_FOUND_COLLECTION: 'Collection not found',

// ✗ Wrong — dynamic message as object key
FIELD_NOT_ALLOWED: (field: string) => `Field not allowed for your role: ${field}`,

// ✓ Correct — dynamic message as standalone exported function
export function collectionFieldNotAllowedForRole(field: string): string {
  return `Field not allowed for your role: ${field}`;
}
```
