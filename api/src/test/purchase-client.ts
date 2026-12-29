import type { ProductId } from '../contracts/purchase';
import type { FastifyInstance } from 'fastify';

// What the app asks about purchases, for the account of a token.
export function createPurchaseClient(app: FastifyInstance) {
  const headers = (token: string) => ({ authorization: `Bearer ${token}` });
  const report = async (
    token: string,
    purchaseToken: string,
    productId: ProductId = 'pro',
  ) =>
    app.inject({
      method: 'POST',
      url: '/purchases',
      payload: { productId, purchaseToken },
      headers: headers(token),
    });
  const readEntitlement = async (token: string) =>
    app.inject({ url: '/purchases/entitlement', headers: headers(token) });
  const entitlement = async (token: string) =>
    (await readEntitlement(token)).json<{
      entitlement: { plan: string; status: string } | null;
    }>().entitlement;
  // 200 with Pro, as only Pro syncs.
  const syncStatus = async (token: string) =>
    (await app.inject({ url: '/sync/pull?after=0', headers: headers(token) }))
      .statusCode;

  return { headers, report, readEntitlement, entitlement, syncStatus };
}
