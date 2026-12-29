# Running the server

Work on the server after it is live. The steps for a release are in [api-release.md](api-release.md).

Sign in with SSH first, then run the commands on the server.

## Rules

- Never add `ports:` to `redis`. The port of `api` always starts with `127.0.0.1:`, as Docker opens any other port past the firewall.
- Never set `trustProxy` in `api/src/app.ts` to `true`. An attacker could then invent an address for each request and pass the rate limits.
- While Google Play Integrity cannot be asked, or its daily quota is used up, sign-up, sign-in, codes, account deletes, changes of how an account is opened, backup codes and purchase reports fail in the app. Users who are signed in keep syncing, and a purchase still reaches its account by its notification.

## Logs

```bash
docker logs --tail=100 nudge-api
```

"Code email was not sent" means that users cannot verify their email or reset their password. "Integrity check could not run" means that nobody can log in: Google does not answer, the quota is used up, or the key is wrong. "Integrity check failed" is one refused request, with its IP address and the part of the verdict that is not good. `ip` there is the limit of 200 checks a day from one address (`maxChecksPerDay` in `integrity-check.ts`), which phones of one mobile network can share. As a warning it is that one user. As an error Google gave no full verdict: if every request has it, a response is off in Play Console ([release.md](release.md#play-integrity)). `deviceRecognitionVerdict` on every request means the strong device integrity label is off there. "Notifications failed" also covers the hourly checks for unpaid accounts and refunds.

## Open the database

```bash
docker exec -it infra-postgres psql -U nudge
docker exec -it nudge-redis redis-cli
```

## Backups

Postgres and its backup are shared with other apps, in the `app-infra` folder next to this repository. Its README tells how to look at the backups, test a restore and reach the database with a desktop program. Redis needs no backup.

After a real restore, before the API starts:

1. Run `UPDATE sync_counters SET change = change + 1000000;`. Without it the phones miss new changes.
2. Delete again the accounts that were deleted since that backup (GDPR).

## Block a user

On your computer, run `bash scripts/manage.sh` and choose "Block a user" or "Unblock a user".

A blocked user cannot log in or use the API. Their phone logs out and erases the data of the account at its next request, unsent changes included. An offline phone keeps it until then. The data on the server stays. A request to delete the account still has to be done.

A block also stops the renewal of their subscription, with no refund. If Google Play does not answer, the block stands but the script fails: run it again. After an unblock the user can turn the renewal on again in Google Play. A renewal turned on while blocked is stopped again.

## Refund a payment

In Play Console > Order management, always turn on "Remove entitlement" (revoke) with a refund. Google tells the server about a revoked order only, so after a refund without it the user keeps Nudge Pro. A test of this with a real order is still open.

## Turn off two-step verification

For a user who lost the authenticator app and every backup code, and writes from the address of the account.

1. Check that the email comes from the address of the account. If in doubt, write to that address and wait for a yes.
2. Run `bash scripts/manage.sh` and choose "Turn off two-step for a user". The account then logs in with the password only.
3. Tell the user that it is done, and to turn it on again.

## Delete an account by email

For a user who asks by email. Answer within 30 days.

1. Check that the email comes from the address of the account. If in doubt, write to that address and wait for a yes.
2. Run `bash scripts/manage.sh` and choose "Delete a user". It stops the renewal of the subscription for good, then erases the account. It cannot be undone. If Google Play does not answer, nothing is deleted: run it again later.
3. Tell the user that it is done, then delete the emails.
