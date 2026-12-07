# StockPulse operations runbook

For whoever runs StockPulse in production: setup checklist, hosting, backups, monitoring, and what to do when something goes wrong.

---

## 1. Production checklist

Do these once before real shops sign up, and check them again after major changes.

### Supabase project

| Where | Setting |
|---|---|
| SQL Editor | Run `supabase/schema.sql`. It is safe to re-run after every update. |
| Authentication → Sign In / Providers → Email | **Confirm email: ON.** Invited admins must confirm through the emailed link. Accounts confirmed automatically cannot claim an invitation. |
| Authentication → Sign In / Providers | Minimum password length **12**. Turn on leaked-password protection if your plan has it. Turn off every provider except Email. |
| Authentication → Multi-Factor | **TOTP: enabled.** Every administrator must use it; the database refuses admin sessions without a verified code. |
| Authentication → URL Configuration | Site URL = the admin portal's address. Remove `localhost` redirect URLs in production. |
| Authentication → Rate Limits | Keep the defaults or lower them. Shop sign-in has its own limits in the database. |
| Project Settings → API | Use only the **publishable / anon** key in `supabase.json`. Never put the secret / service_role key in an app, a repository or a CI log. |
| Database → Backups | A paid plan with daily backups, plus **Point-in-Time Recovery** once real money depends on the data. |
| Project Settings → General | Turn on the spend cap, or set up billing alerts. |

The first super admin: create the user under **Authentication → Users → Add user** while the `admins` table is still empty, then insert the row as described in the README. After that, the database accepts new Supabase accounts only for addresses invited from **Team & Security**.

### Android release

1. Create an upload key once. Store the `.jks` file and its passwords in a password manager; losing them means you can no longer publish updates.
   ```bash
   keytool -genkey -v -keystore stockpulse-upload.jks -keyalg RSA -keysize 2048 -validity 10000 -alias upload
   ```
2. Copy `android/key.properties.example` to `android/key.properties` and fill it in. The file is git-ignored.
3. Change the application id from `com.example.product_scanner_app` to your own reverse-domain id (e.g. `ke.co.yourcompany.stockpulse`) in both `android/app/build.gradle` and `android/app/build.gradle.kts`. Google Play refuses `com.example`, and the id cannot change after the first upload.
4. Build with obfuscation, and keep the symbols so crash reports can still be read:
   ```bash
   flutter build appbundle --release --obfuscate --split-debug-info=build/symbols --dart-define-from-file=supabase.json
   ```
   Without `key.properties` the build prints a warning and signs with the **debug key**. Never publish such a build.
5. Enrol in **Play App Signing** when you upload the first bundle.

---

## 2. Hosting the admin portal

`flutter build web -t lib/main_admin.dart --dart-define-from-file=supabase.json` produces `build/web/`. Serve it **only over HTTPS**, and send the security headers in [`web/_headers`](../web/_headers).

- **Netlify / Cloudflare Pages:** `web/_headers` is copied into the build and applied automatically.
- **Firebase Hosting** (`firebase.json`):
  ```json
  {
    "hosting": {
      "public": "build/web",
      "headers": [{
        "source": "**",
        "headers": [
          {"key": "Content-Security-Policy", "value": "<the value from web/_headers>"},
          {"key": "Strict-Transport-Security", "value": "max-age=31536000; includeSubDomains"},
          {"key": "X-Content-Type-Options", "value": "nosniff"},
          {"key": "X-Frame-Options", "value": "DENY"},
          {"key": "Referrer-Policy", "value": "no-referrer"},
          {"key": "Permissions-Policy", "value": "camera=(self), microphone=(), geolocation=()"}
        ]
      }]
    }
  }
  ```
- **Nginx:**
  ```nginx
  add_header Content-Security-Policy "<the value from web/_headers>" always;
  add_header Strict-Transport-Security "max-age=31536000; includeSubDomains" always;
  add_header X-Content-Type-Options nosniff always;
  add_header X-Frame-Options DENY always;
  add_header Referrer-Policy no-referrer always;
  add_header Permissions-Policy "camera=(self), microphone=(), geolocation=()" always;
  ```

After deploying, open the portal with the browser's developer console open. If anything is blocked by the Content-Security-Policy, add that exact origin to the policy rather than loosening it with `*` or `'unsafe-eval'`. Check the headers with https://securityheaders.com.

Optionally, put the portal behind an IP allow-list, VPN or Cloudflare Access. Only staff ever need it.

---

## 3. Backups and restore

| Layer | What | Where |
|---|---|---|
| Supabase daily backups / PITR | Whole database | Supabase dashboard → Database → Backups |
| `.github/workflows/db-backup.yml` | Encrypted `pg_dump` every night, kept 30 days | GitHub Actions artifacts (needs the `SUPABASE_DB_URL` and `BACKUP_PASSPHRASE` repository secrets) |
| Shop phones | Each shop's sales, stock, debts and expenses | Only on the phone. Owners should use **Export / Backup** regularly; Android cloud backup is deliberately off because it would copy those records unencrypted. |

**Test a restore every quarter:**
1. Download an artifact.
2. Decrypt it: `gpg --decrypt stockpulse-DATE.sql.gz.gpg | gunzip > restore.sql`.
3. Load it into a fresh, throw-away Supabase project.
4. Sign in to that project's admin portal and spot-check it.

Delete the throw-away project afterwards: it contains real personal data.

---

## 4. Monitoring

Check these weekly, or set up alerts where the plan allows:

- **Supabase → Reports / Logs:**
  - spikes in API requests;
  - errors from `shop_sign_in` / `shop_sign_up`;
  - auth errors.
- **Sign-in failures:** a high count points to credential stuffing.
  ```sql
  select date_trunc('hour', attempted_at) h, count(*)
  from public.login_attempts group by 1 order by 1 desc limit 24;
  ```
- **Sign-ups:**
  ```sql
  select date_trunc('hour', attempted_at) h, count(*) filter (where succeeded)
  from public.signup_attempts group by 1 order by 1 desc limit 24;
  ```
- **Admin portal → Audit Log:**
  - unexpected `shop.login_reset`;
  - role changes;
  - bulk deletes;
  - exports.
- **GitHub:**
  - failing CI;
  - Dependabot pull requests;
  - security advisories.

---

## 5. Incidents

### A shop owner says someone else is using their account
1. **Admin portal → Shops → (shop) → Suspend.** This stops all online services at the next check.
2. Confirm the owner's identity by calling back the registered number.
3. **Reset login.** This signs out every device, and the owner must choose a new password.
4. Unsuspend.
5. Ask the owner to review **Account → Signed-in devices**.

### An administrator account may be compromised
1. A super admin removes the account in **Team & Security**. This takes effect immediately, because every request checks the `admins` table.
2. In Supabase: **Authentication → Users → (user)**. Sign the user out of all sessions and delete or reset the account.
3. Review the **Audit Log** for that admin's recent actions, and undo them.
4. If the admin lost their phone (and with it the authenticator), remove their MFA factor in the SQL Editor once you have confirmed who they are:
   ```sql
   delete from auth.mfa_factors
   where user_id = (select id from auth.users where email = 'admin@example.com');
   ```
   The admin sets up a new authenticator at the next sign-in.

### A key or secret has leaked
- **Publishable / anon key:** it is meant to be public. Everything is protected by Row Level Security and functions. Rotate it only if you are moving projects.
- **Secret / service_role key, or a database password:** rotate it at once in **Project Settings → API / Database**, then review the logs and the Audit Log.
- **Server-side hashing secrets.** Rotating them resets the rate-limit history and changes the insights noise. Rotate them with:
  ```sql
  update public.app_secrets
     set value = encode(extensions.gen_random_bytes(32), 'hex');
  ```
- **Android upload key:** request an upload-key reset through Play Console. Play App Signing keeps the app signing key safe.

### Personal data breach
Kenya's Data Protection Act requires notifying the **Office of the Data Protection Commissioner within 72 hours** of becoming aware of a breach that risks people's rights. Affected shops must also be told without undue delay. Record:

- what happened and when;
- which data and how many shops;
- what you did about it.

Keep the Audit Log and Supabase logs from the time.

### Suspension and the offline app
Shops keep working offline. A suspension, password reset or sign-out reaches a phone the next time it is online. A phone that hasn't reached the server for **14 days** must go online before the shop reopens. Suspension blocks online services (catalog lookups, requests, insights), not the shop's own records on its phone.
