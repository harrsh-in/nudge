import { readFile } from 'node:fs/promises';

import { describe, expect, it } from 'vitest';

// The files that set up the server. The rules are in the memory `server`.
const [compose, redis, dockerfile, sites, tls, syncRoutes] = await Promise.all([
  readFile('docker-compose.yml', 'utf8'),
  readFile('redis.yml', 'utf8'),
  readFile('Dockerfile', 'utf8'),
  readFile('nginx/nudge.conf', 'utf8'),
  readFile('nginx/nudge-tls.conf', 'utf8'),
  readFile('src/modules/sync/sync.routes.ts', 'utf8'),
]);

const found = (text: string, pattern: RegExp) =>
  [...text.matchAll(pattern)].map((match) => match[1]);

describe('server files', () => {
  it('opens one port, for this server only, and none for Redis', () => {
    expect(found(compose + redis, /^ +- '?([\d.:]+:\d+)'?$/gmu)).toEqual([
      '127.0.0.1:8010:8000',
    ]);
    expect(sites).toContain('proxy_pass http://127.0.0.1:8010;');
  });

  it('pins every image it takes from outside by its digest', () => {
    const images = [
      // The image of the API is built here.
      ...found(compose + redis, /^ +image: (\S+)$/gmu).filter(
        (image) => image !== 'nudge-api',
      ),
      ...found(dockerfile, /^FROM (\S+)/gmu).filter(
        (image) => image !== 'base',
      ),
    ];
    expect(images.length).toBeGreaterThan(1);
    for (const image of images) {
      expect(image).toMatch(/@sha256:[\da-f]{64}$/u);
    }
  });

  it('lets only Cloudflare in, and says who the visitor is by itself', () => {
    expect(tls).toMatch(/^ssl_verify_client on;$/mu);
    expect(found(sites, /include (nudge\/nudge-tls\.conf);/gu)).toHaveLength(2);
    expect(sites).toContain('proxy_set_header X-Forwarded-For $remote_addr;');
  });

  it('takes a body as large as the sync does', () => {
    const [megabytes] = found(sites, /client_max_body_size (\d+)m;/gu);
    const [bytes] = found(syncRoutes, /maxBodyBytes = ([\d_]+);/gu);
    expect(Number(megabytes) * 1_048_576).toBeGreaterThanOrEqual(
      Number(bytes?.replaceAll('_', '')),
    );
  });

  it('lets the pages load their own style and pictures only', () => {
    expect(sites).toContain(
      `"default-src 'none'; style-src 'self'; img-src 'self'; base-uri 'none'; form-action 'none'; frame-ancestors 'none'"`,
    );
  });
});
