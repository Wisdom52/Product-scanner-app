# Security Policy

## Reporting a vulnerability

Please **do not open a public GitHub issue** for security problems.

Report them privately through GitHub: **Security → Report a vulnerability** on this repository. Include:

- what you found and where (app, admin portal or database function);
- steps to reproduce, and what an attacker could do with it;
- your contact details, if you'd like to hear back.

We aim to acknowledge reports within 3 working days and to fix confirmed issues as quickly as their severity requires. Please give us a reasonable time to fix a problem before you share it publicly. Testing must not touch real shops' data or disrupt the service: use your own test project (see the README's Supabase setup).

## Supported versions

Only the latest release of the shop app and the currently deployed admin portal receive security fixes. The database is patched by re-running `supabase/schema.sql`.

## How StockPulse is secured

A summary for reviewers. Details are in `supabase/schema.sql` and [docs/OPERATIONS.md](docs/OPERATIONS.md).

- **Shop accounts:** phone number and password, checked by database functions. Passwords are stored as bcrypt hashes (cost 12). Sign-in is rate limited per network, per number and globally, with an escalating account lock. Session tokens are random, stored server-side only as SHA-256 hashes, and expire after 90 days without use or 180 days in total. Owners can see and sign out their devices.
- **Shop phones:** the session token is kept in Android Keystore-backed secure storage, behind an app PIN. App data is excluded from Android backups. Shop records (sales, stock, debts) stay on the phone.
- **Admin portal:** Supabase Auth with **mandatory** two-factor authentication (TOTP), enforced by the database. Accounts can only be created for invited addresses. Roles are super admin, catalog editor, support and viewer. Sessions end after 30 minutes of inactivity, and changes are recorded in an audit log.
- **Database:** Row Level Security on every table. Clients reach shop data only through `security definer` functions with a fixed `search_path`. IP addresses are stored only as keyed hashes.
- **Market insights:** opt-in only. Published figures need at least 10 shops, no shop may be more than 40% of a figure, small counties are left out, and figures carry seeded noise.
