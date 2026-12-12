# Module Reference

A NestJS module is the boundary of a feature. It declares what the feature owns (providers, entities, controller), what it needs from outside (imports), and what it makes available to others (exports). Everything inside a module that isn't exported is invisible to the rest of the application.

---

## Anatomy of a module

```typescript
import { Module } from '@nestjs/common';
import { SequelizeModule } from '@nestjs/sequelize';

import { CaslModule } from '@/common/casl/casl.module';

import { CollectionController } from './collection.controller';
import { CollectionDao } from './dao/collection.dao';
import { CollectionEntity } from './collection.entity';
import { CollectionGuard } from './guards/collection.guard';
import { CollectionService } from './collection.service';
import { CollectionValidationService } from './collection-validation.service';
import { OrganisationModule } from '../organisation/organisation.module';

@Module({
  imports: [SequelizeModule.forFeature([CollectionEntity]), CaslModule, OrganisationModule],
  controllers: [CollectionController],
  providers: [CollectionDao, CollectionService, CollectionValidationService, CollectionGuard],
  exports: [CollectionService, CollectionValidationService],
})
export class CollectionModule {}
```

---

## Entities — `SequelizeModule.forFeature()`

Each module registers only the entities it owns:

```typescript
imports: [
  SequelizeModule.forFeature([CollectionEntity]),
],
```

This makes `CollectionEntity` injectable via `@InjectModel` inside this module's DAO. No other module can inject it directly — if another module needs collection data, it imports `CollectionModule` and calls its service. This enforces that cross-module data access always goes through the owning module's service and validation layer, never by a foreign DAO querying the table directly.

---

## Providers

Every class that needs to be injected goes in `providers`. For a typical module this includes:

```typescript
providers: [
  CollectionDao,
  CollectionService,
  CollectionValidationService,  // only if the module has one
  CollectionGuard,              // only if the module has guards
],
```

Guards are providers. They must be in the `providers` array to participate in DI — without this, NestJS cannot resolve their constructor dependencies when `@UseGuards()` is applied.

---

## Imports

### Own entity

Always present — registers the entity with Sequelize for this module:

```typescript
SequelizeModule.forFeature([CollectionEntity]),
```

### Shared infrastructure

Modules like `CaslModule`, `JwtModule`, or a logging module are imported when the providers inside them are needed:

```typescript
CaslModule,   // provides CaslAbilityFactory — needed by guards
```

### Cross-module dependencies

When this module's service or guard needs data from another module, import that module and inject its service directly. Do not reach into another module's DAO or re-register its entity:

```typescript
// collection.module.ts
imports: [OrganisationModule],

// collection.service.ts
constructor(
  private readonly organisationService: OrganisationService,
) {}
```

This only works if `OrganisationModule` exports `OrganisationService`. If it doesn't, add it to `OrganisationModule`'s `exports` array.

---

## Exports

Export what other modules need to inject. Nothing else.

```typescript
exports: [CollectionService, CollectionValidationService],
```

Common reasons to export:

| What                             | Why                                                                   |
| -------------------------------- | --------------------------------------------------------------------- |
| `CollectionService`           | Another module's service needs to call it for cross-domain operations |
| `CollectionValidationService` | Another module's guard or service needs to run collection checks   |

Do not export `CollectionDao` — DAOs are an internal implementation detail. Other modules access data through the service, not the DAO.

There is no fixed rule on what every module must export. Export based on what consumers actually need. A module with no consumers exports nothing.

---

## Naming and file location

| Thing         | Convention                             |
| ------------- | -------------------------------------- |
| Module class  | `CollectionModule`                  |
| File name     | `collection.module.ts`              |
| File location | `src/<module>/collection.module.ts` |

The module file sits at the root of its feature folder, alongside the controller, service, and entity.

---

## Full feature folder structure

```
src/collection/
├── collection.module.ts
├── collection.controller.ts
├── collection.service.ts
├── collection-validation.service.ts   ← on demand
├── collection.entity.ts
├── collection.errors.ts               ← on demand
├── dao/
│   └── collection.dao.ts
├── dto/
│   ├── request/
│   │   ├── create-collection.request.dto.ts
│   │   ├── update-collection.request.dto.ts
│   │   └── guard-requests.ts             ← on demand
│   ├── response/
│   │   └── collection.response.dto.ts
│   └── collection-filter.dto.ts       ← internal, on demand
└── guards/
    ├── collection.guard.ts            ← on demand
    └── require-collection-action.decorator.ts
```
