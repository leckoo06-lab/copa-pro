export default {
  async fetch(request, env) {
    const url = new URL(request.url);
    const asset = await env.ASSETS.fetch(request);
    if (asset.status !== 404 || /\.[a-z0-9]+$/i.test(url.pathname)) return asset;

    const fallbackUrl = new URL('/index.html', url.origin);
    return env.ASSETS.fetch(new Request(fallbackUrl, request));
  }
};
