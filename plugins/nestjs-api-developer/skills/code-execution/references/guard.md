# Guard Reference

Guards enforce authentication, authorization, or any business rule that must be resolved before a handler executes. There is no single required shape — whether a guard extends `AuthGuard`, uses CASL, or stands completely independent depends on what the guard is responsible for.

The examples assume the project has a base `AuthGuard` (which verifies the caller and sets `request.requester`) and a CASL ability factory. Read the project's own auth guard first — the identity provider (JWT, Firebase, Auth0, sessions…) and its constructor dependencies are project-specific; mirror them, do not copy the ones below.

---

## Anatomy of a module guard

```typescript
import {
  BadRequestException,
  CanActivate,
  ExecutionContext,
  ForbiddenException,
  Injectable,
  NotFoundException,
} from '@nestjs/common';
import { Reflector } from '@nestjs/core';
import { isUUID } from 'class-validator';

import { AuthService } from '@/modules/auth/auth.service';
import { CaslAbilityFactory } from '@/common/casl/casl-ability.factory';
import { Action } from '@/common/casl/casl.enums';
import { AuthGuard } from '@/common/guards/auth.guard';

import { CollectionErrors } from '../collection.errors';
import { CollectionValidationService } from '../collection-validation.service';
import { CollectionRequest } from '../dto/request/guard-requests';

import { COLLECTION_ACTION_KEY } from './require-collection-action.decorator';

/**
 * After {@link AuthGuard}, loads the collection by path `id`, then enforces CASL using {@link RequireCollectionAction}.
 */
@Injectable()
export class CollectionGuard extends AuthGuard implements CanActivate {
  constructor(
    authService: AuthService, // whatever the base AuthGuard needs — mirror its constructor
    private readonly collectionValidationService: CollectionValidationService,
    private readonly caslAbilityFactory: CaslAbilityFactory,
    protected readonly reflector: Reflector,
  ) {
    super(authService, reflector);
  }

  async canActivate(context: ExecutionContext): Promise<boolean> {
    await super.canActivate(context);

    const request = context.switchToHttp().getRequest<CollectionRequest>();
    const collectionId = request.params.id;

    if (!collectionId || !isUUID(collectionId, '4')) {
      throw new BadRequestException(CollectionErrors.BAD_REQUEST_INVALID_COLLECTION_ID);
    }

    // Throws NotFoundException when the collection does not exist
    const collection = await this.collectionValidationService.getValidatedCollection(collectionId);

    const ability = this.caslAbilityFactory.createForUser(request.requester);
    const action = this.reflector.get<Action>(COLLECTION_ACTION_KEY, context.getHandler()) ?? Action.Read;

    if (!ability.can(action, collection)) {
      if (action === Action.Read) {
        throw new NotFoundException(CollectionErrors.NOT_FOUND_COLLECTION);
      }
      throw new ForbiddenException(CollectionErrors.FORBIDDEN_ACCESS_COLLECTION);
    }

    request.collection = collection;

    return true;
  }
}
```

---

## Choosing the guard shape

### Extend AuthGuard when auth is a precondition

If the guard's logic depends on knowing who the caller is — loading a resource they own, checking their permissions — auth must run first. Extending `AuthGuard` and calling `super.canActivate(context)` as the first line makes this structural: it is impossible to use the guard without auth running.

```typescript
export class CollectionGuard extends AuthGuard implements CanActivate {
  async canActivate(context: ExecutionContext): Promise<boolean> {
    await super.canActivate(context); // throws UnauthorizedException if invalid
    // identity is guaranteed from here
  }
}
```

When extending `AuthGuard`, `reflector` must be declared `protected` (not `private`) so it can be passed to `super()`. Dependencies used only by the subclass are `private`.

### Implement CanActivate directly when auth is not a precondition

Guards for public endpoints, webhooks, rate limiting, feature flags, or any rule that doesn't depend on caller identity implement `CanActivate` directly with no inheritance:

```typescript
@Injectable()
export class WebhookSignatureGuard implements CanActivate {
  canActivate(context: ExecutionContext): boolean {
    const request = context.switchToHttp().getRequest<Request>();
    return this.isValidSignature(request);
  }
}
```

### Use CASL when the business requirement calls for it

CASL is not a default — it is used when the project has role- or ownership-based access control that needs to be checked against a loaded entity. Guards that enforce simpler rules (signature present, flag enabled, param valid) do not need CASL. The decision is driven by what the business rule actually is.

---

## The canActivate sequence

Guards that load a resource and check CASL permissions follow this order:

1. **Auth** — `await super.canActivate(context)` — throws if unauthenticated
2. **Param validation** — check the route param exists and is a valid UUID before hitting the database
3. **Entity fetch** — load the resource via the module's validation service (`getValidated<Entity>`), which throws `NotFoundException` if not found
4. **CASL check** — build the ability for `request.requester`, read the required action from the handler's metadata, check `ability.can(action, entity)`
5. **Attach to request** — assign the loaded entity to a typed field on the request for downstream use
6. **Return true**

---

## Param validation

Validate the route param before the lookup. A malformed ID that reaches the DAO produces a confusing database error instead of a clean 400:

```typescript
const collectionId = request.params.id;

if (!collectionId || !isUUID(collectionId, '4')) {
  throw new BadRequestException(CollectionErrors.BAD_REQUEST_INVALID_COLLECTION_ID);
}
```

Use `isUUID` from `class-validator` — the same library used in request DTOs, already a project dependency.

---

## CASL permission check

The guard builds a CASL ability for the authenticated requester and checks it against the loaded entity:

```typescript
const ability = this.caslAbilityFactory.createForUser(request.requester);
const action = this.reflector.get<Action>(COLLECTION_ACTION_KEY, context.getHandler()) ?? Action.Read;

if (!ability.can(action, collection)) {
  if (action === Action.Read) {
    throw new NotFoundException(CollectionErrors.NOT_FOUND_COLLECTION); // don't leak existence
  }
  throw new ForbiddenException(CollectionErrors.FORBIDDEN_ACCESS_COLLECTION);
}
```

Two rules on failure:

- **Read action** → throw `NotFoundException`, not `ForbiddenException`. Telling a caller they lack read access confirms the resource exists — returning 404 is safer.
- **Any other action** → throw `ForbiddenException` with a message from the module's errors file.

The action defaults to `Action.Read` when no decorator is present — the guard is safe to apply without a companion decorator.

---

## Companion action decorator

Each module guard has a paired decorator that sets the required CASL action on a handler:

```typescript
// guards/require-collection-action.decorator.ts
import { SetMetadata } from '@nestjs/common';
import { Action } from '@/common/casl/casl.enums';

export const COLLECTION_ACTION_KEY = 'collectionAction';
export const RequireCollectionAction = (action: Action) => SetMetadata(COLLECTION_ACTION_KEY, action);
```

Applied at the route level:

```typescript
@Patch(':id')
@UseGuards(CollectionGuard)
@RequireCollectionAction(Action.Update)
updateCollection(@Param('id') id: string, @Body() dto: UpdateCollectionRequestDto) { ... }
```

Without the decorator, the guard defaults to `Action.Read`.

---

## Attaching the entity to the request

After a successful CASL check, the guard assigns the loaded entity to the request. The controller and service can then use it without re-fetching:

```typescript
request.collection = collection;
```

This requires a custom request interface typed to the module — see below.

---

## Custom request interface

A custom request interface is created **only when the guard attaches an entity to the request**. It lives at `dto/request/guard-requests.ts` inside the module:

```typescript
// src/collection/dto/request/guard-requests.ts
import { Request } from 'express';
import { CollectionEntity } from '../../collection.entity';
import { RequesterDto } from '@/common/dto/requester.dto';

export interface CollectionRequest extends Request {
  requester: RequesterDto;
  collection: CollectionEntity;
}
```

`requester` is always present on guarded requests — set by `AuthGuard` on the base request. The module-specific field (`collection`) is what makes a custom interface necessary.

The guard and controller both use this type:

```typescript
// in guard
const request = context.switchToHttp().getRequest<CollectionRequest>();

// in controller
@Get(':id')
getCollection(@Req() request: CollectionRequest) {
  return this.collectionService.getCollection(request.collection);
}
```

---

## Applying guards

```typescript
@Get(':id')
@UseGuards(CollectionGuard)
getCollection(@Req() request: CollectionRequest) { ... }

@Patch(':id')
@UseGuards(CollectionGuard)
@RequireCollectionAction(Action.Update)
updateCollection(@Req() request: CollectionRequest, @Body() dto: UpdateCollectionRequestDto) { ... }
```

The guard can be applied at controller level if every route in that controller requires the same resource check.

---

## Naming and file location

| Thing                    | Convention                                                      |
| ------------------------ | --------------------------------------------------------------- |
| Guard class              | `CollectionGuard`                                            |
| Guard file               | `src/<module>/guards/collection.guard.ts`                    |
| Action decorator         | `RequireCollectionAction`                                    |
| Action decorator file    | `src/<module>/guards/require-collection-action.decorator.ts` |
| Action key constant      | `COLLECTION_ACTION_KEY` — same file as decorator             |
| Custom request interface | `src/<module>/dto/request/guard-requests.ts`                    |

Guards are added to the `providers` array of their module.
