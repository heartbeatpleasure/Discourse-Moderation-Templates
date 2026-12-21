# Discourse-Moderation-Templates

Version 0.1.5 · Chris

Staff can preview a template in Discourse’s Suspend and Silence dialogs, apply it to the native Custom reason, and restore the original draft. Only the native submit action applies a sanction. The plugin does not look up users, detect duplicates, send mail, or resolve review items.

## Install on staging

1. Extract the single folder into the Discourse plugins directory. Keep the directory name **Discourse-Moderation-Templates** exactly as written. Check that plugin.rb sits directly inside it. For container installs, use your persistent build process so the folder is present during asset compilation and after rebuilds.
2. Rebuild and restart Discourse. The feature starts disabled. Enable **moderation_templates_enabled** and reload the staff session.
3. As an administrator open **Admin → Plugins → Moderation Templates** at `/admin/plugins/moderation-templates`. The English example is available for Suspend only. Review it against your policy and notification procedure before staff use. Set the duration explicitly if desired.
4. Save the list and reopen moderation dialogs. A stale save returns 409. Copy unsaved edits before reloading. Removing every entry leaves an empty list. The initial example only appears when there is no stored catalog.

## Staff workflow

- Use the separate Moderation template selector above the duration. Leave the native reason set to Custom. Select a template and review the preview. Click **Apply template**. Existing draft text, including a quoted post, may be replaced after confirmation. Empty message text clears the previous message. Restore original fields returns to the pre-template draft and duration.
- Forever calls the native Discourse Forever shortcut and requires confirmation. For Hours, Days, Months and Years, a zero duration uses the original selection, which can include a suggested penalty from Discourse. Positive durations run from the moment of application in the moderator's browser. Calendar months adjust for month-end. Check the actual end date, especially around daylight saving changes.
- Clearing **editable** prevents submission through this form if the applied text or a prescribed duration differs. Restore the original fields to use the normal controls. This is a form safeguard. Users with native moderation rights can still apply sanctions directly.
- Verify the account and any additionally selected users. Check the post action, profile removal and delivery options. A review workflow can already have deletion selected. The plugin leaves those values untouched.
- Check every message after switching to a native reason. Native controls may retain a previous message. Cancel and reopen to reload templates after policy changes.

## Records and DSA reporting

Discourse receives the final plain reason, message and end date with its normal review and classification data. No new reason key, parallel sanction record or delivery queue is created. Native permissions, message delivery, review resolution, expiry and staff logging remain under core control. Existing reports counting native actions should continue to count them. Reports grouping by preset keys or matching text may need adjustment. Historical reasons have no plugin dependency. Template usage and exact notice delivery cannot be inferred reliably from a template name.

The potentially public reason should contain no evidence, linked usernames or personal details. Put case-specific facts, policy references and appeal information in the appropriate private notice and records. The example alone is not a complete decision notice. Never infer common ownership solely from a shared IP. Staff notes are reusable instructions, not case files. They are returned to staff browsers and excluded from the penalty payload. Do not put secrets in them.

The catalog and its current revision use PluginStore under the exact plugin name and catalog_v1. Only administrators can save. Moderators receive active rows only. Disabling the setting and refreshing removes the integration. Removing the plugin and rebuilding leaves native records and normally retains PluginStore data. Back up the database before removal. There is no automatic purge, version archive or downgrade migration.

## Compatibility and checks

The integration targets PenalizeUser and AdminPenaltyReason as implemented in the inspected December 2026 Discourse source. The dialog lacks a dedicated extension outlet. The adapter watches for Suspend and Silence calls to the modal service, wraps the permission and submit getters on the actual component class, and inserts a panel once the form is mounted. A scoped observer is disconnected when the modal is destroyed. There are no core file edits. A changed module path can break an asset build. A changed getter, modal service or selector may leave only the original controls. Separate third-party dialogs, API calls and bulk actions are outside scope. The interface and example are English.

From the plugin directory, run `ruby test/catalog_test.rb` in a standalone process and `node --test test/panel_test.mjs`. From a configured Discourse test checkout run `LOAD_PLUGINS=1 bundle exec rspec plugins/Discourse-Moderation-Templates/spec/requests/templates_spec.rb`.

### Staging acceptance checklist

Use test accounts and a mail sink. Do not use production members.

1. Build with the exact mixed-case directory. Test admin navigation, direct refresh, create, reorder, disable, delete, empty save and a stale second browser tab. Verify anonymous and regular users cannot fetch the catalog. Check that moderators cannot write.
2. Open Suspend and Silence from user administration and each applicable review queue on desktop and mobile. Verify one panel, correct active choices, native presets and Custom. Check the panel with both visibility settings and a disabled user action.
3. Verify Cancel, quote replacement, switching, undo, fixed and editable text, blank message, month-end and a 14-day duration. Check that opening another user never shows the prior draft. Test an unavailable catalog and a stale open dialog.
4. Compare a native action with a template action. Check the target, actual stored deadline, user card, mail sink, staff log and review resolution. With classification enabled test Back, Next, Cancel and Submit, including a failed submission. Confirm no staff note appears and only one action is recorded. Compare existing Data Explorer counts and reason filters.
5. Edit and delete the template. Disable and reload. Verify previous reasons, active sanctions, manual reversal, expiry and standard controls. Remove the plugin on staging and rebuild. Verify again, then reinstall and check retention.

Do not deploy if a supported dialog fails, the preview differs from the submitted values, or a classification or review action changes unexpectedly.

## Security review · 0.1.5

Reviewed the complete 0.1.4 plugin and the 0.1.5 changes against the [OWASP Top 10 (2025)](https://top10.owasp.org/2025/). This is a defensive source review with isolated checks. Production configuration, installed Discourse build, remote repository, container, authentication provider, proxy and other plugins are outside this review.

| Category | Controls and remaining verification |
| --- | --- |
| A01 Access control | Logged-in staff may read active templates. Only admins may save or read drafts. Both actions check the enable flag. A modal requests only its action. Verify roles on staging. |
| A02 Misconfiguration | Disabled by default. Private, no-store responses. The catalog body uses a dedicated Rails filter key. Check cache headers and proxy, app and error logs on staging. |
| A03 Supply chain | No new third-party dependencies or runtime downloads. The plugin inherits Discourse and browser dependencies. Review upstream changes and deploy a reviewed revision. |
| A04 Cryptography | No custom cryptography, credentials or keys. PluginStore and backups contain plaintext templates. Keep case details out. Verify HTTPS, storage and backup protection separately. |
| A05 Injection | Fixed storage keys, bounded JSON, typed allowlist, plain text preview and escaped admin fields. Discourse handles final rendering. Review links, markup and mail delivery on staging. |
| A06 Design | Applying a template fills a draft. The plugin never submits a penalty. Check target and additional account selection after confirmation. The editable flag is a UI guard, not a server permission. |
| A07 Authentication | Native login, request forgery protection and staff checks remain in place. Test real session expiration, CSRF, staff MFA and API-key policy on the host. |
| A08 Integrity | Revision and lock on save. A database transaction includes the catalog and audit event. The modal checks freshness at Apply. Already applied drafts are not recalled or rechecked by the native submit endpoint. |
| A09 Logging and monitoring | Staff action moderation_templates_updated records actor, revision and counts only. No template content is included in that event. Monitor changes and rejected requests through existing infrastructure. No new alert delivery service. |
| A10 Exceptional conditions | Invalid data, stale edits, failed persistence and unavailable revision checks stop the affected operation. Test transaction rollback on the deployed database. |

### Upgrade and acceptance

- Apply the changed files over **0.1.4**, rebuild and refresh all staff tabs. The update request now expects the filtered body key moderation_templates_catalog. Old editor tabs must reload. No migration or catalog reset is required.
- The per-account limits are 120 catalog reads and 20 writes per minute, including staff. Applying a template adds a revision read. These limits rely on the native Discourse limiter and do not replace request size limits at the reverse proxy.
- Use the RSpec command above in a Discourse test checkout with an isolated test database. Standalone Ruby and Node tests do not exercise the Rails stack.
- On staging, save a test template with a unique, non-sensitive staff note. Check the custom staff event, normal request logs, member-visible reason and mail sink. The marker belongs only in authorized template data and preview. Verify a template save adds no suspension or silence to your reporting queries.
- Open a template in one session, change it in another, then apply from the first session. The form must remain unchanged. Reload the dialog to use the current policy. Repeat with a canceled confirmation and an unavailable catalog. Verify that native Custom still works.
- Existing moderators retain the power to use the native form. Staff can read active instructions and copy text manually. Do not rely on browser controls for mandatory approval or prevention of deliberate staff misconduct.
