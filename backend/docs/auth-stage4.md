# Stage 4.1 - Backend Auth and Admin authorization

The operator confirmed Stage 3 Core was applied to Development. No migration,
RLS/ACL change, account/Admin provisioning, bucket creation or application data
write is performed by this implementation.

## Request flow

1. `requireAuth(authService, accessSource)` accepts one Bearer header, calls
   Supabase `auth.getUser(accessToken)` against the configured project, and
   fetches that verified user's `user_access` row through a fresh JWT-scoped
   client. It never derives role/status from email, frontend input or metadata.
2. `requireActiveUser` requires trusted server access, role user/admin and status
   active. A blocked User or Admin is rejected with 403 ACCOUNT_BLOCKED.
3. `requireAdmin` additionally requires role admin. User active gets 403 FORBIDDEN.

Existing routes use the compatibility `authenticate` wrapper, which composes
requireAuth and requireActiveUser. Existing role guards and new requireAdmin
share the same assertRole policy. Do not mount a business route with requireAuth
alone; chain requireActiveUser or requireAdmin too. Access is fetched each
request, so blocking is enforced on the next request; in-flight work is not
retroactively cancelled.

## GET /api/auth/me

Alias `/api/v1/auth/me` is retained with exactly the same DTO. Bearer access
token required; no query/body/owner/role input accepted.

```json
{
  "data": {
    "id": "verified-user-uuid",
    "email": "user@example.invalid",
    "role": "user",
    "roleSource": "trusted_server",
    "accountStatus": "active",
    "adminEnabled": false
  }
}
```

Only the current user's verified id/email and public access decision are
returned. Email may be null. There is no user_metadata/app_metadata, raw Auth
response, JWT, refresh token, API key, service key or database error in this DTO.
All responses retain no-store and the existing structured error/requestId format.

| Condition | HTTP/code |
|---|---|
| Missing/malformed Bearer token | 401 UNAUTHENTICATED |
| Token rejected/expired at Supabase Auth | 401 INVALID_TOKEN |
| Active User/Admin | 200 on auth/me |
| Blocked User/Admin | 403 ACCOUNT_BLOCKED |
| User on Admin route | 403 FORBIDDEN |
| Access row absent or malformed | 403 ACCESS_NOT_READY |
| Source disabled, table/RLS/grant unavailable | 503 ACCESS_SOURCE_UNAVAILABLE |
| Auth network/outage/rate-limit/invalid upstream response | 503 AUTH_UPSTREAM_UNAVAILABLE |

## Configuration and server key

`ACCESS_SOURCE=user_access` is the default. An explicit disabled value fails
closed in development/test/production; it is not a way to bypass blocked status.
Set it to user_access in backend/.env if an older local configuration disabled it.
The actual table must exist and permit authenticated own-row SELECT. A missing
row/table never triggers automatic creation or role promotion.

`SUPABASE_URL` and `SUPABASE_PUBLIC_KEY` bind Auth and user-context reads to the
same project. `SUPABASE_ADMIN_KEY` is a server-only secret/service_role key used
by existing privileged services only after authorization. Identity/access reads
do not use it, so absence of that key does not turn users into Admins or prevent
ordinary auth/me. Never put it in VITE_*, Flutter dart-define, response, log or URL.

Stage 3 read/write and MVP gates remain independent. Enabling account access
does not approve a bucket, MVP schema or Lessons/Media writes. An active Admin
may pass authorization and still get STAGE3_DISABLED from a disabled business
module; this is different from a 403 role denial. No admin is auto-created and
there is no signup endpoint accepting a requested application role.

## React Admin integration

The existing React AuthProvider already signs in via Supabase Auth, keeps the
access token, calls `/api/v1/auth/me` and checks verified id matches the current
session id plus roleSource=trusted_server, accountStatus=active and
adminEnabled=true. It remains compatible without a frontend change.

For a new caller, send `Authorization: Bearer <session.access_token>` to
`GET /api/auth/me`. Retain the same guard and clear old viewer state on account
change/logout. UI guards are convenience only; server guards authorize every
request. Handle 401 by restoring/re-authenticating the session, 403 as blocked or
forbidden, and 503 as configuration/upstream failure (not a bad password).

The existing AdminApi client deliberately accepts `/api/v1/*` paths; continue
using the retained alias there. A future switch to the short alias would require
an explicit client allowlist change. Do not broaden it to arbitrary URLs.

## Validation boundaries

Run `npm run check --prefix backend` for typecheck, unit/HTTP tests and build.
New tests intercept all Supabase requests and use mock token identifiers. They
cover the six required authorization outcomes, expired-token rejection, public
DTO/key protection, disabled/missing source, dynamic blocking and concurrent
user-context separation. This is not real JWT signature, Supabase RLS or live
Admin/User integration acceptance.

Live acceptance still requires operator-owned Development Admin/User/blocked
accounts, their real sessions and an approved running backend. Do not send
passwords/tokens through chat or infer Admin from email/metadata. No accounts
are created for tests. No fixture or migration runner is invoked by this stage.
