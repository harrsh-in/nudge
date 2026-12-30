# Test matrix

What the tests prove, by area. Expected values come from the source named, never from the code.

- Sources: `P` = `.serena/memories/product.md`, `U` = `ui.md`, `N` = `notifications.md`, `A` = `accounts.md`, `S` = `sync.md`, `D` = `usage_data.md`, `M` = `mobile.md`, `V` = `docs/visual-design.md`, `C` = contract in `api/src/contracts/` or a doc comment.
- App tests are in `mobile/test/`, API tests in `api/src/`.
- A new case gets a row here and a test in the same change.

## Repeat rules

| Case                                                                                                   | Source | Test file         |
| ------------------------------------------------------------------------------------------------------ | ------ | ----------------- |
| Every day, Feb 29 too                                                                                  | P      | `recurrence_test` |
| Each weekday alone, sets, all 7                                                                        | P      | `recurrence_test` |
| Dates 1, 28, 29, 30, 31 and last, in 28, 29, 30 and 31 day months; a month without the date is skipped | P      | `recurrence_test` |
| Dates of the year, Jan 1, Dec 31, Feb 29 only in leap years                                            | P      | `recurrence_test` |
| Some days per period is on every day                                                                   | P      | `recurrence_test` |
| Incomplete rule is refused: no day, no date, count 0, above the days of the period                     | V      | `recurrence_test` |
| Every type survives save and load; no rule means every day                                             | P      | `recurrence_test` |
| Summary text of each type, "Last" after the dates                                                      | V      | `recurrence_test` |

## Log, streak, score

| Case                                                                                      | Source | Test file          |
| ----------------------------------------------------------------------------------------- | ------ | ------------------ |
| Done, Failed, Skipped, pending, upcoming, not on the day                                  | P      | `habit_log_test`   |
| Before the start, on the start, on the end, after the end                                 | P      | `habit_log_test`   |
| Past unmarked day shows pending, counts as failed                                         | P      | `habit_log_test`   |
| Marks off the schedule after an edit of start, end or repeat count nowhere                | P      | `habit_log_test`   |
| Late mark mends the streak                                                                | P      | `habit_stats_test` |
| Skip and open day neither add nor break; fail and missed day break                        | P      | `habit_stats_test` |
| Current and best streak differ                                                            | P      | `habit_stats_test` |
| Score rounding, 0, 100, none; skipped and open left out                                   | P      | `habit_stats_test` |
| Score color at 75, 50, 25                                                                 | V      | `habit_stats_test` |
| Month and year spans at their ends; a week over New Year belongs to the year it starts in | P      | `habit_stats_test` |
| No score when the period is longer than the span                                          | P      | `habit_stats_test` |

## Some days per period

| Case                                                                     | Source | Test file          |
| ------------------------------------------------------------------------ | ------ | ------------------ |
| Done at the goal, open while the period runs, failed once over           | P      | `habit_log_test`   |
| Goal never above the days the item is on (start, end, short month)       | P      | `habit_log_test`   |
| Skipped days lower the goal to the days left                             | P      | `habit_log_test`   |
| A period with every day skipped is Skipped: streak kept, score unchanged | P      | `habit_stats_test` |
| A period with a lowered goal that is not met fails                       | P      | `habit_log_test`   |
| No goal chip when the goal is 0                                          | V      | `day_list_test`    |

## Numeric items

| Case                                                                        | Source | Test file           |
| --------------------------------------------------------------------------- | ------ | ------------------- |
| No number, 0, below, at, above the target                                   | P      | `numeric_log_test`  |
| Below the target: open today, failed once past                              | P      | `numeric_log_test`  |
| Failed and skipped numbers count in totals; average over all scheduled days | P      | `numeric_log_test`  |
| New target judges today only; a skipped day stays skipped                   | P      | `numeric_log_test`  |
| Reset clears number, target and note; note and number are apart             | P      | `numeric_log_test`  |
| Up to 1 crore and 2 decimals; more cannot be typed                          | P      | `numeric_item_test` |
| Short number formats, at the K and M limits                                 | C      | `numeric_log_test`  |

## Today list

| Case                                                                                          | Source | Test file        |
| --------------------------------------------------------------------------------------------- | ------ | ---------------- |
| Order: late (oldest first), open, finished; in a group by time, no time last, priority, title | V      | `day_order_test` |
| Late task only on today, until the end of the day it is done                                  | P, V   | `day_list_test`  |
| Finished rows move 4 s after the last mark, pending ones at once; no wait across days         | U      | `day_list_test`  |
| The disc sets Done from Pending, and Pending from Done, Skipped and Failed                    | U      | `day_list_test`  |
| Moved date of a Done single task: Pending on the new date                                     | P      | `item_flow_test` |
| "x of y done", "All done for today", hidden on empty and future days                          | V      | `day_order_test` |
| Time color at 30 minutes before and after, only while pending, per period only today          | V      | `day_order_test` |

## Dates and time

| Case                                          | Source | Test file                           |
| --------------------------------------------- | ------ | ----------------------------------- |
| Range 24 years back and ahead, both ends      | P      | `dates_test`                        |
| Day changes at midnight                       | P      | `dates_test`, `today_provider_test` |
| Day count across summer time                  | C      | `dates_test`                        |
| Stored date and time formats, 00:00 and 23:59 | M      | `dates_test`                        |
| 12-hour times at midnight and noon            | N      | `dates_test`                        |
| End of Pro has its hour on the last day only  | V      | `dates_test`                        |
| Weeks start on Monday; leap year and year end | P      | `dates_test`                        |
| Clock set back keeps the last write           | S      | `sync_data_test`                    |

## Free, Pro and locks

| Case                                                                                          | Source | Test file                              |
| --------------------------------------------------------------------------------------------- | ------ | -------------------------------------- |
| 4, 5 and 6 items                                                                              | P      | `kept_items_test`, `free_limit_test`   |
| Finished tasks free a place, oldest locked first; failed and skipped take one; deleted do not | P      | `kept_items_test`                      |
| Rank: result days of the last 30 (day 30 in, day 31 out), latest mark, priority               | P      | `kept_items_test`                      |
| Chosen first, open stay open                                                                  | P      | `kept_items_test`                      |
| Locked: hidden on Today and reminders, shown locked in Plans, deletable                       | P      | `item_locks_test`, `locked_views_test` |
| Delete of an open item unlocks the best locked one                                            | P      | `item_locks_test`                      |
| Undo of that delete puts back the state before                                                | P      | `pro_flow_test`                        |
| Every status before, at and after the paid time; lifetime never ends                          | P      | `entitlement_test`                     |
| Banner 8 and 7 days ahead and on the last day; closed, it comes back at 3 and 1               | P, V   | `keep_items_test`                      |
| Pro again opens all                                                                           | P      | `pro_flow_test`                        |
| A clock set back brings no Pro back; the server's time sets it right                          | P      | `entitlement_test`, `pro_test`         |
| Countdown: days, then hours in the last 24 h, then minutes; calendar days                     | P      | `dates_test`, `keep_items_test`        |

## Notifications

| Case                                                          | Source | Test file                                               |
| ------------------------------------------------------------- | ------ | ------------------------------------------------------- |
| One per scheduled day with no result; none at or before now   | N      | `plan_notifications_test`                               |
| End date, single task date, per period until met              | P, N   | `plan_notifications_test`                               |
| Overview lists all items; "Nothing planned today."            | N, V   | `plan_notifications_test`                               |
| Day 30 planned, day 31 not; at most 200, soonest first        | N      | `plan_notifications_test`                               |
| After the end of Pro only open items                          | P      | `plan_notifications_test`                               |
| Mark done, Snooze 5 to 30, snooze over midnight keeps its day | N, C   | `sync_notifications_test`                               |
| Buttons of locked and deleted items do nothing                | P      | `sync_notifications_test`                               |
| Permission, exact alarms off, plan refused                    | N      | `sync_notifications_test`, `notification_settings_test` |
| Alarm screen: Stop, Snooze, back                              | N      | `alarm_app_test`                                        |

## Items and forms

| Case                                                                                     | Source | Test file                                                          |
| ---------------------------------------------------------------------------------------- | ------ | ------------------------------------------------------------------ |
| Title 1 to 50, note 200, category 30, unit 20; only spaces refused; an emoji counts once | P, S   | `create_screen_test`, `entry_sheet_test`, `categories_screen_test` |
| Numeric needs a target above 0 and a unit                                                | P, C   | `create_screen_test`                                               |
| Kind and tracking fixed once saved; single task has no repeat                            | P      | `create_screen_test`                                               |
| Double tap on Save saves once                                                            | C      | `create_screen_test`                                               |
| Delete asks, Undo, soft delete keeps results and log                                     | P      | `item_flow_test`                                                   |
| Done, undo, delete and restart for each kind; data on the disk and settings read again   | M      | `item_flow_test`                                                   |
| Every change of status or number is logged, notes and edits not                          | P      | `activities_test`                                                  |

## Categories

| Case                                                   | Source | Test file                                   |
| ------------------------------------------------------ | ------ | ------------------------------------------- |
| 14 defaults, Other locked, delete moves items to Other | P      | `categories_test`, `categories_screen_test` |
| Name needed, up to 30, not taken twice                 | P, C   | `categories_test`                           |
| Icon search by group, name and word, no match          | V      | `categories_test`                           |
| Custom color by hex and sliders                        | V      | `categories_screen_test`                    |

## Sync

| Case                                                          | Source | Test file                                                      |
| ------------------------------------------------------------- | ------ | -------------------------------------------------------------- |
| 500 rows in one push, 501 in two                              | S      | `sync_data_test`                                               |
| Last write wins, delete against edit                          | S      | `sync_data_test`                                               |
| Refused rows not sent again; stop on logout; dropped download | S      | `sync_data_test`                                               |
| Offline changes go up when back online                        | S      | `account_flow_test`                                            |
| Login, first download, logout, second account                 | S, A   | `account_flow_test`, `first_download_test`, `start_login_test` |
| Ended login and block erase the synced data                   | A      | `sync_triggers_test`, `blocked_account_test`                   |

## Accounts, paywall, consent

| Case                                                                 | Source                    | Test file                                                        |
| -------------------------------------------------------------------- | ------------------------- | ---------------------------------------------------------------- |
| Password 8 to 128 with 4 character kinds, strength at 15             | A                         | `password_rules_test`                                            |
| Name, email, code and repeat checks                                  | A                         | `password_rules_test`, `account_pages_test`                      |
| Server refusals, offline screen, back waits                          | A, U                      | `account_pages_test`, `account_screen_test`, `auth_failure_test` |
| Two-step, backup codes, passkeys                                     | A                         | `two_step_test`, `passkeys_test`                                 |
| Plans, purchase states, restore, plan change, refund                 | P, V                      | `paywall_test`                                                   |
| Double tap on Continue buys once                                     | C                         | `paywall_test`                                                   |
| Status line of Settings for each plan state                          | V                         | `pro_settings_test`                                              |
| Nothing sent before a yes; no typed text; new policy asks again      | D                         | `consent_test`, `usage_data_test`, `usage_events_test`           |
| Forced update, offline never locks                                   | P                         | `force_update_test`, `is_older_version_test`                     |
| Every account request sends a proof; sync, logout, name do not       | A                         | `play_integrity_test`, `auth.routes.test.ts`, `integrity-check`  |
| A refusal Google can fix opens its screen first                      | V                         | `account_pages_test`                                             |
| Login page warns of the other phone; dialog after a new password     | A, V                      | `account_pages_test`                                             |
| Leaked password: highlighted button, choice not kept                 | A                         | `account_pages_test`, `account_screen_test`                      |
| Delete of a renewing account says it stops, with no refund           | V                         | `account_screen_test`                                            |
| What takes away is red; keeping is the main button                   | U                         | `account_screen_test`, `start_login_test`                        |
| QR code dark on white; no keyboard; no "trust this phone"            | V, A                      | `two_step_test`                                                  |
| A passkey cookie goes with the next request only                     | A                         | `passkeys_test`                                                  |
| A code works 5 minutes; a login ends after 30 days unused            | `web/public/privacy.html` | `auth.routes.test.ts`                                            |
| A passkey is added only while logged in, under the account id        | A                         | `passkey.test.ts`                                                |
| Locked items come after the open ones; repeat rule in category color | V                         | `locked_views_test`, `plans_screen_test`                         |

## Money, from both sides

A paying user never loses what was paid for, and nothing is used unpaid.

| Case                                                                                          | Source | Test file                                                                  |
| --------------------------------------------------------------------------------------------- | ------ | -------------------------------------------------------------------------- |
| Paid: Pro, acknowledged once, later when Google could not be told                             | P      | `money-flows.test.ts`                                                      |
| Paid but never told by the app: the notification gives it                                     | A      | `money-flows.test.ts`                                                      |
| Pending: nothing until paid; a cancelled one is not kept                                      | P      | `money-flows.test.ts`, `purchases.routes.test.ts`                          |
| Unknown token, wrong product, another account's purchase, two accounts at once: nothing       | P      | `money-flows.test.ts`                                                      |
| Cancel keeps Pro until the paid end; grace keeps it; hold and pause lock                      | P      | `money-flows.test.ts`, `purchases.routes.test.ts`                          |
| Renewal, also with its notification lost                                                      | P      | `money-flows.test.ts`                                                      |
| Google Play down: what is stored stays, ended stays ended                                     | P      | `money-flows.test.ts`                                                      |
| Refund or revoke locks at once and for good, also with a new account                          | P      | `money-flows.test.ts`                                                      |
| Double charge: one refund leaves the other; lifetime refund leaves the paid subscription time | P      | `money-flows.test.ts`                                                      |
| Lifetime, account delete and block stop the renewal, never twice                              | P      | `money-flows.test.ts`, `purchases.routes.test.ts`, `notifications.test.ts` |
| Plan change: old counts until the new one is paid                                             | P      | `money-flows.test.ts`                                                      |
| Account deleted as unpaid only with no payment, and never while Google cannot be asked        | A      | `delete-unpaid.test.ts`                                                    |
| A refunded subscription is cancelled for good, also when the stop failed at first             | P      | `money-flows.test.ts`                                                      |
| App: server down at payment, the next start takes it                                          | P      | `money_flow_test`                                                          |
| App: a refund locks over the free limit and deletes nothing                                   | P      | `money_flow_test`                                                          |

## Screens

| Case                                                                   | Source | Test file                                 |
| ---------------------------------------------------------------------- | ------ | ----------------------------------------- |
| Empty, read error, failed save                                         | V      | each screen test                          |
| 200% text, sideways, small phone                                       | V      | each screen test                          |
| Contrast in both themes                                                | V      | `app_colors_test`                         |
| Screen reader names                                                    | V      | `today_screen_test`, `account_pages_test` |
| Only shared buttons and sheets                                         | M      | `shared_widgets_test`                     |
| Every screen with long text at 200%, both themes, upright and sideways | V      | `screens_test`                            |
| Tap areas of 48 and a name on each, on every screen                    | V      | `screens_test`                            |
| No ripple or shadow; written colors and corners have one home          | U      | `shared_widgets_test`                     |
| Settings sections and rows in order, logged in and out                 | U      | `account_settings_test`                   |
| Offline: privacy link and usage data switch stay on                    | U      | `account_settings_test`                   |
| A new item in 3 taps                                                   | P      | `today_screen_test`                       |
| A swipe on a row of Today never changes the day                        | U      | `today_screen_test`                       |
| Messages close after 4 seconds, 8 after a no to usage data             | V      | `today_screen_test`, `consent_test`       |
| Activity opens from Today only; the same choices on Plans and Calendar | P      | `plans_screen_test`, `calendar_tab_test`  |

## Home screen widget

Kotlin tests are in `mobile/android/app/src/test/`: `cd mobile/android && ./gradlew :app:testDebugUnitTest`.

| Case                                                                                  | Source | Test file              |
| ------------------------------------------------------------------------------------- | ------ | ---------------------- |
| Seven days of items with their texts, streak, late tasks, order; locked ones left out | P, V   | `widget_snapshot_test` |
| Taps saved once with their time, in order; a later change wins; locked and deleted    | M      | `widget_events_test`   |
| Redrawn at each midnight and at a lock; a broken widget leaves reminders planned      | M      | `widget_events_test`   |
| No item kept without a widget; filled when one is added, emptied when the last goes   | U      | `widget_events_test`, `NudgeWidgetProviderTest` |
| A number, an entry or a new habit opens, once; another day or item opens nothing      | V, U   | `widget_links_test`    |
| Mark, open and close a row, the choices, double tap, single task, numeric item        | U, V   | `WidgetTapsTest`       |
| Unreadable data, taps on top, ticked rows stay, unticked go back, locks, the count    | P, U   | `WidgetDataTest`       |
| Theme of one widget, priority colors, true copy of the colors                         | V      | `WidgetColorsTest`, `app_colors_test` |
| What is drawn: head, bar, empty texts, rows, pills, choices, theme, 100 rows          | V, P   | `WidgetViewsTest`      |
| Tags of a row wrap to the width, also after a resize; a reused row keeps none         | U      | `WidgetWrapTest`       |
| A tap on the phone side: saved, queued, reminder removed, app opened with no data     | M, U   | `WidgetTapReceiverTest` |
| The theme screen saves, or changes nothing; a removed widget keeps nothing            | V      | `WidgetThemeActivityTest` |
| Parts out of reach of other apps, no timer                                            | M      | `android_rules_test`   |

## Rules of notifications, updates and files

| Case                                                                                                                | Source | Test file                                        |
| ------------------------------------------------------------------------------------------------------------------- | ------ | ------------------------------------------------ |
| A renewing plan keeps its reminders past the renewal                                                                | P      | `item_locks_test`                                |
| A button and the daily background task plan further                                                                 | N      | `sync_notifications_test`, `first_download_test` |
| An alarm stops after 10 minutes; Stop marks nothing; a mark from a button is logged                                 | N, P   | `sync_notifications_test`                        |
| A picked reminder asks for the permission again                                                                     | N      | `create_screen_test`                             |
| Forced update: the lock is not kept, reminders go on                                                                | P      | `force_update_test`                              |
| Saved icon names are never renamed or removed                                                                       | P      | `categories_test`                                |
| PostHog: no replay, survey, flag or native crash; no other tracking package                                         | D      | `usage_data_test`                                |
| Each synced column is in the API contract                                                                           | S      | `limits_test`                                    |
| Android: no backup, no links, only the alarm over the lock screen, HTTPS                                            | M, N   | `android_rules_test`                             |
| Web pages: no script or cookie, nothing from other sites, own links work; refund and privacy facts; no "encrypted"  | N, D   | `web_pages_test`                                 |
| Server files: one local port, images by digest, only Cloudflare, body limit                                         | C      | `api/src/server-files.test.ts`                   |
| Lost Redis signs nobody out; two-step stays on after a new password; a block keeps the data and an unblock frees it | A, P   | `modules/auth`, `modules/sync`, `money-flows`    |

## On a phone

`bash scripts/phone-test.sh` (about 30 minutes, erases the data of the app).

| Case                                                                    | Source |
| ----------------------------------------------------------------------- | ------ |
| First open: permission first, then usage data                           | N      |
| Cold start under 1 second                                               | P      |
| Items and marks stay after a forced stop and an update                  | M      |
| Airplane mode: the red line comes and goes                              | U      |
| New time zone with the app closed: 10:00 there                          | N      |
| Reminder on its minute; Mark done and Snooze with the app closed        | N      |
| Alarm: sound; Stop, Back and Snooze leave the app closed; ends after 10 | N      |
| Alarm over a locked, sleeping phone                                     | N      |
| Reminders planned again after a restart                                 | N      |

The home screen widget, by hand:

| Case                                                                                    | Source |
| --------------------------------------------------------------------------------------- | ------ |
| A ticked row stays about 4 seconds, then moves down with no flicker                     | U      |
| A widget just added fills itself within seconds                                         | U      |
| App swiped away: Done shows at once, its reminder does not ring, the app shows Done     | M      |
| A tap on a row opens its four choices, a second row closes the first, a choice closes   | V      |
| Dark, then Light on one widget changes only that widget                                 | V      |
| Time set to 23:59: the list of the new day appears, all Pending                         | P      |
| With the app closed, a numeric row opens its number dialog and the plus a new habit     | V      |
| With the app open and closed, the arrow of a row opens its entry sheet                  | U      |

`flutter test integration_test/app_test.dart` and `bash scripts/e2e.sh` cover the database, login and sync on a phone.

## API

| Case                                                                                            | Source | Test file                                                    |
| ----------------------------------------------------------------------------------------------- | ------ | ------------------------------------------------------------ |
| Each field of a row: missing, wrong type, at and over its limit, NUL, year 0                    | S, C   | `contracts/*.test.ts`                                        |
| Checks between fields: end after start, reminder needs time, target and unit, number and target | C      | `contracts/action.test.ts`, `contracts/entry.test.ts`        |
| Push of 500 and 501 rows over all tables; pull query                                            | S      | `contracts/sync.test.ts`, `modules/sync/sync.routes.test.ts` |
| Access for each status, at the paid time, 24 hour margin, grant                                 | P      | `modules/purchases/entitlement.test.ts`                      |
| Purchases, refunds, unpaid accounts                                                             | P, A   | `modules/purchases/*.test.ts`                                |
| Auth, two-step, passkeys, integrity                                                             | A      | `modules/auth/*.test.ts`, `modules/integrity/*.test.ts`      |
| Version gate, health, config, logs                                                              | P, C   | `modules/version-gate`, `modules/health`, `config`, `lib`    |

## Cannot be automated here

- Real Google Play payments, refunds and Pub/Sub: need the app from Google Play and a tester account. What Google answers after a refund or a plan change is from its docs, not tried.
- Play Integrity: Google approves only the app from Google Play.
- Passkeys and the authenticator app: the real domain and a fingerprint.
- The deploy, backups and nginx on the server.
