// dig-macro, based on OpenMacro XTernal
// SPDX-License-Identifier: AGPL-3.0-only
//
// The backup update source, a Cloudflare Worker with its releases in the
// RELEASES KV namespace. Anyone can read the latest release; only a request
// with ADMIN_TOKEN (a secret on the Worker) can publish one, which
// tools/PublishBackup.ps1 does. The macro checks each release's signature
// itself, so this Worker does not.
//
//   GET /latest             { version, zip, sig } with the download addresses
//   GET /dig-macro.zip      the release ZIP
//   GET /dig-macro.zip.sig  its signature, Base64 text
//   PUT /release            ZIP as the body, X-Version and X-Signature headers

const ZIP_NAME = "dig-macro.zip";
const SIG_NAME = "dig-macro.zip.sig";
const VERSION_PATTERN = /^\d{1,3}\.\d{1,3}\.\d{1,3}$/;
const SIGNATURE_PATTERN = /^[A-Za-z0-9+/=]{100,1000}$/;
const MAX_ZIP_BYTES = 20 * 1024 * 1024;

export default {
  async fetch(request, env) {
    const url = new URL(request.url);
    if (request.method === "GET" && url.pathname === "/latest")
      return latest(url, env);
    if (request.method === "GET" && url.pathname === "/" + ZIP_NAME)
      return file(env, "zip", "application/zip");
    if (request.method === "GET" && url.pathname === "/" + SIG_NAME)
      return file(env, "sig", "text/plain; charset=utf-8");
    if (request.method === "PUT" && url.pathname === "/release")
      return publish(request, env);
    return new Response("Not found", { status: 404 });
  },
};

async function latest(url, env) {
  const version = await env.RELEASES.get("version");
  if (!version)
    return new Response("Not found", { status: 404 });
  return Response.json({
    version,
    zip: `${url.origin}/${ZIP_NAME}`,
    sig: `${url.origin}/${SIG_NAME}`,
  }, { headers: { "Cache-Control": "no-store" } });
}

async function file(env, key, contentType) {
  const body = await env.RELEASES.get(key, "arrayBuffer");
  if (body === null)
    return new Response("Not found", { status: 404 });
  return new Response(body, { headers: { "Content-Type": contentType, "Cache-Control": "no-store" } });
}

// The version is written last, so /latest never names a release whose files
// are not all there yet.
async function publish(request, env) {
  if (!env.ADMIN_TOKEN || request.headers.get("Authorization") !== `Bearer ${env.ADMIN_TOKEN}`)
    return new Response("Not found", { status: 404 });
  const version = request.headers.get("X-Version") || "";
  const signature = request.headers.get("X-Signature") || "";
  if (!VERSION_PATTERN.test(version) || !SIGNATURE_PATTERN.test(signature))
    return new Response("Bad request", { status: 400 });
  const zip = await request.arrayBuffer();
  if (zip.byteLength === 0 || zip.byteLength > MAX_ZIP_BYTES)
    return new Response("Bad request", { status: 400 });
  await env.RELEASES.put("zip", zip);
  await env.RELEASES.put("sig", signature);
  await env.RELEASES.put("version", version);
  return new Response(null, { status: 204 });
}
