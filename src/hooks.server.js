/** @type {import('@sveltejs/kit').HandleServerError} */
export function handleError({ error, event, kind }) {
  if (kind === 'unknown') {
    console.error(`[SvelteKit 500] ${event.url.pathname}:`, error);
  }
}
