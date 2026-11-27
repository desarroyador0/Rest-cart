<script>
  import { supabase } from '$lib/supabase';
  import { onMount } from 'svelte';
  import { goto } from '$app/navigation';
  import { leerInvitado, olvidarInvitado, urlInicio } from '$lib/invitado';

  let nombre = $state('');
  let guestId = $state('');
  let sessionId = $state('');
  let restaurante = $state('');
  let etiquetaMesa = $state('');
  let abiertaPor = $state(''); // nombre de quien abrió la cuenta ('' = nadie todavía)
  let hayCuenta = $state(false);
  let cargando = $state(true);
  let procesando = $state(false);
  let errorMsg = $state('');

  let activo = true;

  onMount(() => {
    const invitado = leerInvitado();

    // Sin invitado registrado no hay dashboard: vuelve al inicio
    if (!invitado) {
      goto(urlInicio());
      return;
    }
    nombre = invitado.nombre;
    guestId = invitado.id;
    sessionId = invitado.sessionId;

    cargarMesa();

    // Si alguien abre o cierra la cuenta, el botón se actualiza solo
    let channel = null;
    try {
      channel = supabase
        .channel(`dashboard-${sessionId}`)
        .on('postgres_changes', { event: '*', schema: 'public', table: 'table_sessions' }, (cambio) => {
          const id = cambio.new?.id ?? cambio.old?.id;
          if (!id || id === sessionId) cargarMesa(); // ignora cambios de otras mesas
        })
        .subscribe();
    } catch (e) {
      console.error('Error al conectar con Supabase:', e?.message ?? e);
    }

    return () => {
      activo = false;
      if (channel) supabase.removeChannel(channel);
    };
  });

  async function cargarMesa() {
    try {
      const { data, error } = await supabase
        .from('table_sessions')
        .select('id, is_active, account_opened_by, tables(table_number, restaurants(name))')
        .eq('id', sessionId)
        .maybeSingle();

      if (!activo) return;

      if (error) {
        console.error('Error al cargar la mesa:', error.message);
        errorMsg = 'No pudimos revisar la cuenta compartida. Intenta de nuevo.';
        cargando = false;
        return;
      }

      // La cuenta se cerró (o ya no existe): hay que empezar de nuevo
      if (!data || data.is_active === false) {
        console.warn('La sesión', sessionId, data ? 'está cerrada' : 'no existe', '→ volviendo al inicio');
        olvidarInvitado(sessionId);
        goto(urlInicio({ cerrada: true }));
        return;
      }

      errorMsg = '';
      restaurante = data.tables?.restaurants?.name ?? '';
      const n = String(data.tables?.table_number ?? '');
      etiquetaMesa = /^\d+$/.test(n) ? `Mesa ${n}` : n;
      hayCuenta = !!data.account_opened_by;

      if (data.account_opened_by === guestId) {
        abiertaPor = 'ti';
      } else if (data.account_opened_by) {
        const { data: g } = await supabase
          .from('table_guests')
          .select('guest_name')
          .eq('id', data.account_opened_by)
          .maybeSingle();
        abiertaPor = g?.guest_name ?? '';
      } else {
        abiertaPor = '';
      }

      cargando = false;
    } catch (e) {
      console.error('Error al cargar la mesa:', e?.message ?? e);
      errorMsg = 'No pudimos revisar la cuenta compartida. Intenta de nuevo.';
      cargando = false;
    }
  }

  async function accionCuentaCompartida() {
    if (procesando) return;

    if (hayCuenta) {
      goto('/compartida');
      return;
    }

    // El primero que pulsa la abre; si dos lo hacen a la vez, gana uno y el otro simplemente entra.
    procesando = true;
    errorMsg = '';
    const { error } = await supabase
      .from('table_sessions')
      .update({ account_opened_by: guestId })
      .eq('id', sessionId)
      .is('account_opened_by', null);
    procesando = false;

    if (error) {
      console.error('Error al crear la cuenta:', error.message);
      errorMsg = 'No se pudo crear la cuenta compartida. Intenta de nuevo.';
      return;
    }
    goto('/compartida');
  }

  let textoCuenta = $derived(
    procesando
      ? 'Creando cuenta...'
      : hayCuenta
        ? 'Unirse a la cuenta compartida'
        : 'Crear cuenta compartida'
  );

  let descripcionCuenta = $derived(
    hayCuenta
      ? abiertaPor
        ? `Cuenta abierta por ${abiertaPor}. Entra para ver y agregar platos.`
        : 'Tu mesa ya tiene una cuenta abierta. Entra para ver y agregar platos.'
      : 'Nadie ha abierto la cuenta todavía. Crea una para pedir en grupo.'
  );
</script>

<main class="screen">
  <div class="glow"></div>

  <header class="top">
    <span class="logo">🍔</span>
    <p class="saludo">Hola, <strong>{nombre}</strong></p>
  </header>

  <section class="intro">
    <h1>¿Qué quieres<br />hacer hoy?</h1>
    <p>Elige una opción para empezar.</p>
    {#if etiquetaMesa}
      <p class="mesa">{restaurante ? `${restaurante} · ` : ''}{etiquetaMesa}</p>
    {/if}
  </section>

  <section class="panel">
    {#if errorMsg}
      <p class="error" role="alert">{errorMsg}</p>
    {/if}

    <a class="opcion" href="/carta">
      <span class="icono">📖</span>
      <span class="texto">
        <strong>Ver la carta</strong>
        <small>Mira todos los platos, sin pedir.</small>
      </span>
    </a>

    <button
      class="opcion principal"
      onclick={accionCuentaCompartida}
      disabled={cargando || procesando}
    >
      <span class="icono">👥</span>
      <span class="texto">
        <strong>{cargando ? 'Revisando mesa...' : textoCuenta}</strong>
        <small>{cargando ? 'Un momento' : descripcionCuenta}</small>
      </span>
    </button>

    <a class="opcion" href="/tutorial">
      <span class="icono">💡</span>
      <span class="texto">
        <strong>Tutorial</strong>
        <small>Aprende cómo funciona en un minuto.</small>
      </span>
    </a>
  </section>
</main>

<style>
  .screen {
    position: relative;
    min-height: 100dvh;
    max-width: 430px;
    margin: 0 auto;
    display: flex;
    flex-direction: column;
    overflow: hidden;
    background: linear-gradient(180deg, #1c1c1c 0%, #0b0b0b 100%);
  }

  .glow {
    position: absolute;
    top: 8%;
    left: 50%;
    width: 130%;
    height: 40%;
    transform: translateX(-50%);
    background: radial-gradient(
      ellipse at center,
      rgba(232, 112, 26, 0.55) 0%,
      rgba(232, 112, 26, 0.18) 40%,
      transparent 70%
    );
    filter: blur(30px);
    pointer-events: none;
  }

  .top {
    position: relative;
    z-index: 1;
    display: flex;
    align-items: center;
    justify-content: space-between;
    padding: 1.5rem 1.5rem 0;
  }

  .logo {
    font-size: 1.4rem;
  }

  .saludo {
    margin: 0;
    font-size: 0.85rem;
    color: rgba(255, 255, 255, 0.6);
  }

  .saludo strong {
    color: white;
    font-weight: 600;
  }

  .intro {
    position: relative;
    z-index: 1;
    flex: 1;
    display: flex;
    flex-direction: column;
    justify-content: center;
    padding: 2rem 1.5rem;
  }

  h1 {
    margin: 0 0 0.5rem;
    font-size: 2.2rem;
    font-weight: 700;
    line-height: 1.15;
    color: rgba(255, 255, 255, 0.95);
  }

  .intro p {
    margin: 0;
    font-size: 0.9rem;
    color: rgba(255, 255, 255, 0.55);
  }

  .intro .mesa {
    margin-top: 0.9rem;
    font-size: 0.78rem;
    color: rgba(255, 255, 255, 0.4);
  }

  .panel {
    position: relative;
    z-index: 2;
    display: flex;
    flex-direction: column;
    gap: 0.75rem;
    padding: 1.5rem 1.25rem 2rem;
    border-radius: 28px 28px 0 0;
    background: linear-gradient(
      180deg,
      rgba(255, 255, 255, 0.1) 0%,
      rgba(255, 255, 255, 0.04) 100%
    );
    border-top: 1px solid rgba(255, 255, 255, 0.12);
    backdrop-filter: blur(24px);
    -webkit-backdrop-filter: blur(24px);
  }

  .opcion {
    display: flex;
    align-items: center;
    gap: 1rem;
    width: 100%;
    box-sizing: border-box;
    padding: 1rem 1.1rem;
    border: 1px solid rgba(255, 255, 255, 0.12);
    border-radius: 14px;
    background: rgba(255, 255, 255, 0.06);
    color: white;
    font: inherit;
    text-align: left;
    text-decoration: none;
    cursor: pointer;
    transition: transform 0.15s, background 0.2s, border-color 0.2s;
  }

  .opcion:hover:not(:disabled),
  .opcion:focus-visible {
    transform: translateY(-2px);
    background: rgba(255, 255, 255, 0.1);
    outline: none;
    border-color: rgba(255, 255, 255, 0.3);
  }

  .opcion:disabled {
    opacity: 0.6;
    cursor: wait;
  }

  /* La acción principal va en blanco, como el botón de la pantalla de inicio */
  .opcion.principal {
    background: white;
    color: #111;
    border-color: white;
  }

  .opcion.principal:hover:not(:disabled),
  .opcion.principal:focus-visible {
    background: #f1f1f1;
    border-color: #f1f1f1;
  }

  .icono {
    flex-shrink: 0;
    width: 44px;
    height: 44px;
    display: grid;
    place-items: center;
    font-size: 1.3rem;
    border-radius: 12px;
    background: rgba(255, 255, 255, 0.1);
  }

  .principal .icono {
    background: rgba(232, 112, 26, 0.15);
  }

  .texto {
    display: flex;
    flex-direction: column;
    gap: 0.15rem;
  }

  .texto strong {
    font-size: 0.95rem;
    font-weight: 600;
  }

  .texto small {
    font-size: 0.75rem;
    opacity: 0.6;
    line-height: 1.3;
  }

  .error {
    margin: 0;
    padding: 0.7rem 0.9rem;
    border-radius: 10px;
    font-size: 0.8rem;
    color: #ffd2c2;
    background: rgba(220, 70, 40, 0.2);
    border: 1px solid rgba(220, 70, 40, 0.4);
  }

  @media (prefers-reduced-motion: reduce) {
    .opcion {
      transition: none;
    }
  }
</style>