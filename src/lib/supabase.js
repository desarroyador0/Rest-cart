import { createClient } from '@supabase/supabase-js';

/** @type {import('@supabase/supabase-js').SupabaseClient | null} */
let client = null;

function getClient() {
  if (client) return client;

  const supabaseUrl = import.meta.env.VITE_SUPABASE_URL;
  const supabaseAnonKey = import.meta.env.VITE_SUPABASE_ANON_KEY;

  if (!supabaseUrl || !supabaseAnonKey) {
    throw new Error(
      'Faltan las variables de entorno VITE_SUPABASE_URL y/o VITE_SUPABASE_ANON_KEY. ' +
        'Configúralas en tu archivo .env local o en Netlify (Site configuration > Environment variables) y vuelve a desplegar.'
    );
  }

  client = createClient(supabaseUrl, supabaseAnonKey);
  return client;
}

// Inicialización perezosa: evita fallos 500 durante SSR si las variables aún no están disponibles
// en tiempo de importación del módulo (Supabase solo se usa en el navegador).
export const supabase = new Proxy(
  {},
  {
    get(_target, prop) {
      const instance = getClient();
      const value = instance[prop];
      return typeof value === 'function' ? value.bind(instance) : value;
    }
  }
);
