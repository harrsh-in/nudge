import type { Auth } from './auth';

import { findUserId } from './find-user-id';

// For a user who lost the authenticator and every backup code (user choice). Gives the id of the account of [email], or nothing when there is none.
export async function turnOffTwoStep(
  auth: Auth,
  email: string,
): Promise<string | undefined> {
  const userId = await findUserId(auth, email);
  if (userId === undefined) return undefined;

  const { adapter, internalAdapter } = await auth.$context;
  await internalAdapter.updateUser(userId, { twoFactorEnabled: false });
  await adapter.delete({
    model: 'twoFactor',
    where: [{ field: 'userId', value: userId }],
  });
  return userId;
}
