import { relations } from 'drizzle-orm';
import {
  boolean,
  index,
  integer,
  pgTable,
  text,
  timestamp,
  unique,
  uuid,
} from 'drizzle-orm/pg-core';

// Better Auth reads these tables, so it fixes the key names. Codes and rate limits live only in Redis and have no table.
const timestamps = {
  createdAt: timestamp({ withTimezone: true }).notNull().defaultNow(),
  updatedAt: timestamp({ withTimezone: true })
    .notNull()
    .defaultNow()
    .$onUpdate(() => new Date()),
};

export const users = pgTable('users', {
  id: uuid().primaryKey().defaultRandom(),
  name: text().notNull(),
  email: text().notNull().unique(),
  emailVerified: boolean().notNull().default(false),
  image: text(),
  twoFactorEnabled: boolean().notNull().default(false),
  // Set by scripts/manage-user.ts. A blocked user keeps the account and its data, but cannot use them.
  blockedAt: timestamp({ withTimezone: true }),
  // Pro with no purchase, such as for the reviewer of Google Play.
  proGrantedAt: timestamp({ withTimezone: true }),
  ...timestamps,
});

// The user a row belongs to, and goes with.
export const ownerId = () =>
  uuid()
    .notNull()
    .references(() => users.id, { onDelete: 'cascade' });

export const sessions = pgTable(
  'sessions',
  {
    id: uuid().primaryKey().defaultRandom(),
    userId: ownerId(),
    token: text().notNull().unique(),
    expiresAt: timestamp({ withTimezone: true }).notNull(),
    ipAddress: text(),
    userAgent: text(),
    ...timestamps,
  },
  (table) => [index().on(table.userId)],
);

export const accounts = pgTable(
  'accounts',
  {
    id: uuid().primaryKey().defaultRandom(),
    userId: ownerId(),
    accountId: text().notNull(),
    providerId: text().notNull(),
    accessToken: text(),
    refreshToken: text(),
    idToken: text(),
    accessTokenExpiresAt: timestamp({ withTimezone: true }),
    refreshTokenExpiresAt: timestamp({ withTimezone: true }),
    scope: text(),
    password: text(),
    // False when Have I Been Pwned did not answer, and for passwords from before the check. Nothing checks them again yet. True does not say that the password is safe, as the user can keep a leaked one. That is not stored, or a stolen database would show the weak accounts.
    isPasswordChecked: boolean().notNull().default(false),
    ...timestamps,
  },
  (table) => [
    index().on(table.userId),
    // One login of each kind, such as one password.
    unique().on(table.providerId, table.accountId),
  ],
);

// The authenticator of a user with two-step verification. Better Auth keeps the secret and the backup codes encrypted.
export const twoFactors = pgTable('two_factors', {
  id: uuid().primaryKey().defaultRandom(),
  userId: ownerId().unique(),
  secret: text().notNull(),
  backupCodes: text().notNull(),
  // False until the first code of the authenticator is right.
  verified: boolean().notNull().default(true),
  failedVerificationCount: integer().notNull().default(0),
  lockedUntil: timestamp({ withTimezone: true }),
});

// The public part of each passkey. The private part never leaves the password manager of the user.
export const passkeys = pgTable(
  'passkeys',
  {
    id: uuid().primaryKey().defaultRandom(),
    userId: ownerId(),
    // Of the password manager, such as "Google Password Manager".
    name: text(),
    credentialID: text().notNull().unique(),
    publicKey: text().notNull(),
    counter: integer().notNull(),
    deviceType: text().notNull(),
    backedUp: boolean().notNull(),
    transports: text(),
    aaguid: text(),
    createdAt: timestamps.createdAt,
  },
  (table) => [index().on(table.userId)],
);

// Lets Better Auth read a user with its accounts or sessions in one query.
export const usersRelations = relations(users, ({ many }) => ({
  sessions: many(sessions),
  accounts: many(accounts),
  twoFactors: many(twoFactors),
  passkeys: many(passkeys),
}));

export const sessionsRelations = relations(sessions, ({ one }) => ({
  user: one(users, { fields: [sessions.userId], references: [users.id] }),
}));

export const accountsRelations = relations(accounts, ({ one }) => ({
  user: one(users, { fields: [accounts.userId], references: [users.id] }),
}));

export const twoFactorsRelations = relations(twoFactors, ({ one }) => ({
  user: one(users, { fields: [twoFactors.userId], references: [users.id] }),
}));

export const passkeysRelations = relations(passkeys, ({ one }) => ({
  user: one(users, { fields: [passkeys.userId], references: [users.id] }),
}));
