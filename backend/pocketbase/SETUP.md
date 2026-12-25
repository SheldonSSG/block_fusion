# BLOCK FUSION account backend (PocketBase)

The game remains playable offline. Cloud accounts require a deployed PocketBase instance with HTTPS; no server URL or credentials are embedded in the repository.

## 1. Create the PocketBase auth collection

Create an **Auth** collection named `users`.

- Enable username as an identity field and make it unique (PocketBase auth collections enforce unique identity fields).
- Email can be optional if the PocketBase version/configuration permits username-only auth. Do not expose public email listing.
- Keep password authentication enabled.
- Set a minimum password length of 8 characters.
- Use the default auth token lifetime or a suitably short lifetime; the client stores the token, never the password.

The client registers at `POST /api/collections/users/records` and logs in at `POST /api/collections/users/auth-with-password` using `identity` and `password`.

## 2. Create the progress collection

Create a **Base** collection named `player_progress` with:

- `owner`: Relation to `users`, required, max select 1.
- `payload`: JSON field, required.

Set API rules so a signed-in user can only list/view/update/delete their own row:

- List rule: `@request.auth.id != '' && owner = @request.auth.id`
- View rule: `@request.auth.id != '' && owner = @request.auth.id`
- Create rule: `@request.auth.id != '' && @request.body.owner = @request.auth.id`
- Update rule: `@request.auth.id != '' && owner = @request.auth.id`
- Delete rule: `@request.auth.id != '' && owner = @request.auth.id`

Add a unique index in the collection's SQL indexes: `CREATE UNIQUE INDEX idx_player_progress_owner ON player_progress (owner)`. This prevents duplicate progress rows for one account. Leave public access disabled. The game client sends the authenticated record owner ID; the server rules, not client-side checks, enforce ownership.

## 3. Google sign-in preparation

Google sign-in is the preferred player-facing option, with username/password retained as a fallback and guest play remaining available offline.

1. In Google Cloud Console, create an OAuth 2.0 Client ID for a Web application.
2. Add the exact callback URL `https://YOUR-POCKETBASE-HOST/api/oauth2-redirect` to Authorized redirect URIs.
3. In PocketBase Admin UI, open Collections → users → Options → OAuth2, enable OAuth2, and add the `google` provider using the Google Client ID and Client Secret.
4. Keep the Client Secret only in PocketBase server settings. Never put it in Godot project files or the Android package.
5. Ensure the provider returns a verified email and decide how to map the Google display name/avatar into the user record. The app can then attach its normal `player_progress` record to the PocketBase user ID.

**Important:** this repository currently contains the PocketBase username/password client, not the completed native Google OAuth browser/deep-link flow. The provider can be configured on the backend now, but the Google button should not be advertised as working until the Android callback flow is implemented and tested on a device. Guest progress migration must merge the local and cloud level/star data rather than overwrite either side.

## 4. Configure the game

After deploying PocketBase behind HTTPS, edit `project.godot`:

```ini
[block_fusion]
backend_url="https://YOUR-POCKETBASE-HOST"
```

Do not include a trailing slash. The project already registers `AccountService` as an autoload. The account panel in the game supports registration and login. If the URL is empty, the game stays in local/offline mode.

## 5. Progress and security notes

The cloud payload currently contains only the unlocked level and best star count. Local progress remains available as an offline fallback. After login, cloud progress is merged with local progress by taking the highest unlocked level and best stars per level.

The auth token is stored in the app's local user data so the player does not need to enter the password every launch. This is a practical prototype approach, not hardware-backed secret storage. Never store plaintext passwords or PocketBase admin credentials in the game. Use HTTPS, backups, rate limiting at the hosting layer, and restrict PocketBase admin access.

## 6. Current limitation

The integration code is prepared, but real registration, duplicate-name rejection, and cross-device sync cannot be verified until a PocketBase server is deployed and its HTTPS URL is configured. A successful Godot headless check does not prove that the remote backend is reachable.
