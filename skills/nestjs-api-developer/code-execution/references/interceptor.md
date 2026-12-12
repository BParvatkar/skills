# Interceptor Reference

Interceptors wrap the request/response lifecycle. They run after guards and pipes but before the handler executes, and again after the handler returns — giving them access to both the incoming context and the outgoing response. This project uses interceptors for three things: response transformation, logging/timing, and error mapping.

---

## Anatomy of an interceptor

```typescript
import { CallHandler, ExecutionContext, Injectable, NestInterceptor } from '@nestjs/common';
import { Observable } from 'rxjs';
import { map } from 'rxjs/operators';

@Injectable()
export class ResponseWrapperInterceptor implements NestInterceptor {
  intercept(context: ExecutionContext, next: CallHandler): Observable<any> {
    return next.handle().pipe(map((data) => ({ data })));
  }
}
```

`next.handle()` is the call to the actual handler. Everything before it runs on the way in; everything in `.pipe()` runs on the way out.

---

## Response transformation

Used to wrap or reshape the data returned by the handler before it reaches the client. A common pattern is wrapping every response in a consistent envelope:

```typescript
@Injectable()
export class ResponseWrapperInterceptor implements NestInterceptor {
  intercept(context: ExecutionContext, next: CallHandler): Observable<any> {
    return next.handle().pipe(map((data) => ({ data })));
  }
}
```

Result:

```json
{ "data": { "id": 1, "name": "Reading list" } }
```

Applied globally so every route gets the same envelope without per-route setup:

```typescript
// main.ts
app.useGlobalInterceptors(new ResponseWrapperInterceptor());
```

When a specific route needs a different shape, override at the controller or method level — method-level interceptors run after global ones:

```typescript
@Get(':id')
@UseInterceptors(FlatResponseInterceptor)
getCollection() { ... }
```

---

## Logging and request timing

Interceptors have access to both the request context and the response timing, making them the right place for logging request duration:

```typescript
@Injectable()
export class LoggingInterceptor implements NestInterceptor {
  private readonly logger = new Logger(LoggingInterceptor.name);

  intercept(context: ExecutionContext, next: CallHandler): Observable<any> {
    const request = context.switchToHttp().getRequest<Request>();
    const { method, url } = request;
    const start = Date.now();

    return next.handle().pipe(
      tap(() => {
        this.logger.log(`${method} ${url} — ${Date.now() - start}ms`);
      }),
    );
  }
}
```

Typically registered globally — there is rarely a reason to log only some routes:

```typescript
app.useGlobalInterceptors(new LoggingInterceptor());
```

---

## Error mapping

Used to catch exceptions thrown by the handler and remap them — for example, converting Sequelize-specific errors into clean HTTP exceptions before NestJS's exception filter sees them:

```typescript
import { catchError } from 'rxjs/operators';
import { throwError } from 'rxjs';
import { BadRequestException } from '@nestjs/common';
import { UniqueConstraintError } from 'sequelize';

@Injectable()
export class SequelizeExceptionInterceptor implements NestInterceptor {
  intercept(context: ExecutionContext, next: CallHandler): Observable<any> {
    return next.handle().pipe(
      catchError((error) => {
        if (error instanceof UniqueConstraintError) {
          return throwError(() => new BadRequestException('A record with these details already exists'));
        }
        return throwError(() => error); // re-throw anything else unchanged
      }),
    );
  }
}
```

Always re-throw errors that are not being handled — swallowing unknown exceptions silently breaks error visibility.

---

## Applying interceptors

| Scope      | How                                        | When to use                                          |
| ---------- | ------------------------------------------ | ---------------------------------------------------- |
| Global     | `app.useGlobalInterceptors()` in `main.ts` | Logging, response envelope, Sequelize error mapping  |
| Controller | `@UseInterceptors()` on the class          | Interceptor applies to all routes in that controller |
| Method     | `@UseInterceptors()` on a handler          | One-off override or addition for a specific route    |

Multiple interceptors execute in order — global first, then controller, then method. When using `APP_INTERCEPTOR` in `AppModule` instead of `useGlobalInterceptors`, the interceptor participates in DI and can have injected dependencies:

```typescript
// app.module.ts
providers: [
  {
    provide: APP_INTERCEPTOR,
    useClass: LoggingInterceptor,
  },
],
```

Use `APP_INTERCEPTOR` when the interceptor needs to inject a service (e.g. a logger service). Use `useGlobalInterceptors()` in `main.ts` for stateless interceptors with no dependencies.

---

## What interceptors are not for

**Business rule validation** — belongs in `ValidationService`.

**Auth or permission checks** — belongs in guards. Guards run before interceptors; using an interceptor for auth means it runs too late in the lifecycle.

**DTO validation** — belongs in `ValidationPipe`.

---

## Naming and file location

| Thing                       | Convention                                         |
| --------------------------- | -------------------------------------------------- |
| Class name                  | `LoggingInterceptor`, `ResponseWrapperInterceptor` |
| File name                   | `logging.interceptor.ts`                           |
| Shared / global interceptor | `src/common/interceptors/<n>.interceptor.ts`       |
| Module-specific interceptor | `src/<module>/interceptors/<n>.interceptor.ts`     |
