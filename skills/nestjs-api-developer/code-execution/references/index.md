# References Index

These references encode one opinionated NestJS layering: Controller → Service →
(ValidationService) → DAO → Entity, with Sequelize (`sequelize-typescript`) on
Postgres, CASL for resource authorization, and `@nestjs/swagger` for docs. The
examples use a neutral `Collection` domain (collections owned by an
organisation, holding items). Treat names and fields as illustrations — the
patterns are what to follow. When the project's existing code differs on
style, the project wins; when it differs on ORM or auth provider, keep the
layering and use the project's own tools.

Before writing any file, load references in this order:

## 1. Cross-Cutting (always load both, every time)

| Topic                                | File                       |
| ------------------------------------ | -------------------------- |
| Exception throwing + error constants | `references/exceptions.md` |
| Decorators + enriched requests       | `references/decorator.md`  |

These apply to every component. Load them before the component reference.

---

## 2. Component Reference (load the one that matches what you're writing)

| Writing a...       | Read                               |
| ------------------ | ---------------------------------- |
| Controller         | `references/controller.md`         |
| Service            | `references/service.md`            |
| DAO                | `references/dao.md`                |
| Validation service | `references/validation-service.md` |
| DTO                | `references/dto.md`                |
| Entity             | `references/entity.md`             |
| Guard              | `references/guard.md`              |
| Module             | `references/module.md`             |
| Pipe               | `references/pipe.md`               |
| Interceptor        | `references/interceptor.md`        |
| Decorator          | `references/decorator.md`          |

---

## Loading rules

- Never load all reference files — load only what you need for the current file
- If writing a controller, you load: `exceptions.md` + `decorator.md` + `controller.md`
- If you are writing multiple components in sequence, reload the component
  reference each time — do not carry assumptions from the previous component
- If a reference file is missing, note it in Issues and fall back to reading
  2–3 existing project files of that type instead
