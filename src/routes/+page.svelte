<script>
  import { supabase } from '$lib/supabase';
  import { onMount } from 'svelte';
  import { goto } from '$app/navigation';
  import {
    leerInvitado,
    guardarInvitado,
    olvidarInvitado,
    leerMesa,
    guardarMesa
  } from '$lib/invitado';

  const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;
  const SELECT_MESA = 'id, restaurant_id, table_number, restaurants(name)';

  // cargando | sin-mesa | mesa-invalida | error | listo
  let estado = $state('cargando');
  let mesa = $state(null); // { restaurante, etiqueta }
  let sessionId = $state('');

  let nombre = $state('');
  let recordado = $state(null); // invitado de este dispositivo, si sigue en la sesión
  let conflicto = $state(null); // invitado existente con el mismo nombre
  let cargando = $state(false);
  let mensaje = $state('');
  let info = $state('');
  let campoNombre = $state();

  // "José  " y "jose" cuentan como el mismo nombre
  const normalizar = (t) =>
    t
      .normalize('NFD')
      .replace(/\p{Diacritic}/gu, '')
      .replace(/\s+/g, ' ')
      .trim()
      .toLowerCase();

  // "1" -> "Mesa 1", "Mesa 2" se queda igual
  const etiquetaMesa = (n) => (/^\d+$/.test(String(n).trim()) ? `Mesa ${String(n).trim()}` : n);

  onMount(async () => {
    try {
      const params = new URLSearchParams(window.location.search);
      if (params.get('cerrada')) info = 'La cuenta anterior se cerró. Puedes empezar una nueva.';

      const mesaParam = params.get('mesa');
      const mesaGuardada = leerMesa()?.id ?? '';

      if (mesaParam && !UUID.test(mesaParam)) {
        estado = 'mesa-invalida';
        return;
      }

      // 1) Busca la mesa del QR, la guardada en el dispositivo o, si no hay QR, una de ejemplo de la BD
      let fila = null;
      const mesaId = mesaParam || (UUID.test(mesaGuardada) ? mesaGuardada : '');

      if (mesaId) {
        const { data, error: errMesa } = await supabase
          .from('tables')
          .select(SELECT_MESA)
          .eq('id', mesaId)
          .maybeSingle();

        if (errMesa) {
          console.error('Error al buscar la mesa:', errMesa.message);
          estado = 'error';
          return;
        }
        fila = data;

        // Si venía explícitamente en el QR y no existe, avisamos que es inválida
        if (!fila && mesaParam) {
          estado = 'mesa-invalida';
          return;
        }
      }

      if (!fila) {
        const { data, error: errEjemplo } = await supabase
          .from('tables')
          .select(SELECT_MESA)
          .order('created_at', { ascending: true })
          .order('table_number', { ascending: true })
          .limit(1)
          .maybeSingle();

        if (errEjemplo) {
          console.error('Error al buscar una mesa de ejemplo:', errEjemplo.message);
          estado = 'error';
          return;
        }
        fila = data;
      }

      if (!fila) {
        estado = 'sin-mesa';
        return;
      }

      mesa = { restaurante: fila.restaurants?.name ?? '', etiqueta: etiquetaMesa(fila.table_number) };
      guardarMesa({ id: fila.id, restaurantId: fila.restaurant_id });

      // 2) Sesión activa de la mesa (la crea si no hay, o abre una nueva si la anterior venció)
      const { data: idSesion, error: errSesion } = await supabase.rpc('abrir_sesion_mesa', {
        p_table_id: fila.id
      });
      if (errSesion || !idSesion) {
        console.error('Error al abrir la sesión:', errSesion?.message);
        estado = 'error';
        return;
      }
      sessionId = idSesion;

      // 3) ¿Este dispositivo ya estaba registrado en ESTA sesión?
      const guardado = leerInvitado();
      if (guardado && guardado.sessionId === idSesion) {
        const { data, error } = await supabase
          .from('table_guests')
          .select('id, guest_name')
          .eq('id', guardado.id)
          .eq('session_id', idSesion)
          .maybeSingle();

        if (error) console.error('No se pudo verificar al invitado:', error.message);
        else if (data) recordado = data;
        else olvidarInvitado();
      } else if (guardado) {
        olvidarInvitado(); // era de otra sesión (la cuenta anterior ya se cerró)
      }

      estado = 'listo';
    } catch (e) {
      console.error('Error al iniciar la mesa:', e?.message ?? e);
      estado = 'error';
    }
  });

  function continuarComo(invitado) {
    guardarInvitado({ id: invitado.id, nombre: invitado.guest_name, sessionId });
    goto('/dashboard');
  }

  function noSoy() {
    olvidarInvitado();
    recordado = null;
  }

  function otroNombre() {
    conflicto = null;
    mensaje = 'Prueba agregando tu apellido o una inicial para diferenciarte.';
    campoNombre?.focus();
  }

  async function buscarRepetido(limpio) {
    const { data, error } = await supabase
      .from('table_guests')
      .select('id, guest_name')
      .eq('session_id', sessionId);
    if (error) return { error };
    return { repetido: data.find((g) => normalizar(g.guest_name) === normalizar(limpio)) };
  }

  function fallar(texto, error) {
    console.error(texto, error?.message ?? error);
    mensaje = texto;
    cargando = false;
  }

  async function comenzar() {
    const limpio = nombre.trim().replace(/\s+/g, ' ');
    if (!limpio) {
      mensaje = 'Escribe tu nombre para continuar.';
      return;
    }

    cargando = true;
    mensaje = '';

    // 1) Si ya hay alguien con ese nombre, preguntamos en vez de crear un duplicado
    const busqueda = await buscarRepetido(limpio);
    if (busqueda.error) return fallar('No pudimos conectar con la mesa. Intenta de nuevo.', busqueda.error);
    if (busqueda.repetido) {
      conflicto = busqueda.repetido;
      cargando = false;
      return;
    }

    // 2) Nombre libre: registramos al invitado
    const { data, error } = await supabase
      .from('table_guests')
      .insert({ session_id: sessionId, guest_name: limpio })
      .select('id, guest_name')
      .single();

    if (error?.code === '23505') {
      // Otro dispositivo registró ese nombre justo ahora
      const otra = await buscarRepetido(limpio);
      if (otra.repetido) {
        conflicto = otra.repetido;
        cargando = false;
        return;
      }
    }
    if (error || !data) return fallar('Hubo un error al unirse a la mesa.', error);

    cargando = false;
    continuarComo(data);
  }
</script>

<main class="screen">
  <div class="glow"></div>

  <div class="logo">🍔</div>

  <div class="hero">
    <img
      src="/imagen-comida-referencia.jpg"
      alt="Plato de comida"
      onerror={(e) => {
        e.currentTarget.onerror = null;
        e.currentTarget.src =
          'https://images.unsplash.com/photo-1568901346375-23c9450c58cd?q=80&w=700&auto=format&fit=crop';
      }}
    />
  </div>

  <section class="panel">
    <h1>Satisfy your<br />cravings.</h1>

    {#if mesa}
      <p class="mesa">{mesa.restaurante ? `${mesa.restaurante} · ` : ''}{mesa.etiqueta}</p>
    {/if}

    <div class="dots">
      <span class="dot active"></span>
      <span class="dot"></span>
      <span class="dot"></span>
    </div>

    {#if info}
      <p class="info" role="status">{info}</p>
    {/if}

    {#if estado === 'cargando'}
      <p class="mesa">Un momento...</p>
    {:else if estado === 'sin-mesa'}
      <p class="aviso">Escanea el código QR de tu mesa para empezar.</p>
    {:else if estado === 'mesa-invalida'}
      <p class="aviso">Este código no corresponde a ninguna mesa. Pide ayuda al personal.</p>
    {:else if estado === 'error'}
      <p class="aviso">No pudimos conectar con la mesa.</p>
      <button onclick={() => location.reload()}>Reintentar</button>
    {:else if recordado}
      <button onclick={() => continuarComo(recordado)}>Continuar como {recordado.guest_name}</button>
      <button class="sec" onclick={noSoy}>No soy {recordado.guest_name}</button>
    {:else if conflicto}
      <div class="conflicto" role="alert">
        <p>Ya hay alguien llamado <strong>{conflicto.guest_name}</strong> en la mesa. ¿Eres tú?</p>
        <button onclick={() => continuarComo(conflicto)}>Sí, soy yo</button>
        <button class="sec" onclick={otroNombre}>No, usar otro nombre</button>
      </div>
    {:else}
      <form
        onsubmit={(e) => {
          e.preventDefault();
          comenzar();
        }}
      >
        <input
          type="text"
          bind:this={campoNombre}
          bind:value={nombre}
          placeholder="Ingresa tu nombre"
          aria-label="Nombre del invitado"
          autocomplete="given-name"
        />
        <button type="submit" disabled={cargando}>
          {cargando ? 'Conectando...' : 'Order Now'}
        </button>
      </form>
    {/if}

    {#if mensaje}
      <p class="error" role="alert">{mensaje}</p>
    {/if}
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
    top: 38%;
    left: 50%;
    width: 130%;
    height: 55%;
    transform: translateX(-50%);
    background: radial-gradient(
      ellipse at center,
      rgba(232, 112, 26, 0.75) 0%,
      rgba(232, 112, 26, 0.25) 40%,
      transparent 70%
    );
    filter: blur(30px);
    pointer-events: none;
  }

  .logo {
    position: absolute;
    top: 1.5rem;
    left: 1.5rem;
    font-size: 1.4rem;
    z-index: 2;
  }

  .hero {
    position: relative;
    flex: 1;
    display: flex;
    align-items: center;
    justify-content: center;
    padding: 4.5rem 1.5rem 1.5rem;
    z-index: 1;
  }

  .hero img {
    width: min(78vw, 330px);
    aspect-ratio: 1;
    object-fit: cover;
    border-radius: 50%;
    filter: drop-shadow(0 25px 35px rgba(0, 0, 0, 0.6));
  }

  .panel {
    position: relative;
    z-index: 2;
    display: flex;
    flex-direction: column;
    align-items: center;
    gap: 1.1rem;
    padding: 2rem 1.5rem;
    border-radius: 28px 28px 0 0;
    background: linear-gradient(180deg, rgba(255, 255, 255, 0.1) 0%, rgba(255, 255, 255, 0.04) 100%);
    border-top: 1px solid rgba(255, 255, 255, 0.12);
    backdrop-filter: blur(24px);
    -webkit-backdrop-filter: blur(24px);
  }

  h1 {
    margin: 0;
    text-align: center;
    font-size: 1.9rem;
    font-weight: 700;
    line-height: 1.2;
    color: rgba(255, 255, 255, 0.95);
  }

  .mesa {
    margin: -0.4rem 0 0;
    font-size: 0.75rem;
    color: rgba(255, 255, 255, 0.5);
  }

  .dots {
    display: flex;
    gap: 0.4rem;
    align-items: center;
  }

  .dot {
    width: 6px;
    height: 6px;
    border-radius: 999px;
    background: rgba(255, 255, 255, 0.35);
  }

  .dot.active {
    width: 22px;
    background: white;
  }

  form,
  .conflicto {
    width: 100%;
    display: flex;
    flex-direction: column;
    gap: 1.1rem;
  }

  .conflicto p {
    margin: 0;
    text-align: center;
    font-size: 0.9rem;
    line-height: 1.4;
    color: rgba(255, 255, 255, 0.8);
  }

  .conflicto strong {
    color: white;
  }

  input {
    width: 100%;
    box-sizing: border-box;
    padding: 0.95rem 1.1rem;
    border-radius: 12px;
    border: 1px solid rgba(255, 255, 255, 0.15);
    background: rgba(255, 255, 255, 0.06);
    color: white;
    font: inherit;
    font-size: 0.95rem;
    outline: none;
    transition: border-color 0.2s;
  }

  input::placeholder {
    color: rgba(255, 255, 255, 0.4);
  }

  input:focus {
    border-color: #e8701a;
  }

  button {
    width: 100%;
    padding: 1rem;
    border: 1px solid white;
    border-radius: 12px;
    background: white;
    color: #111;
    font: inherit;
    font-weight: 600;
    font-size: 0.95rem;
    cursor: pointer;
    transition: transform 0.15s, opacity 0.2s;
  }

  button.sec {
    background: transparent;
    color: white;
    border-color: rgba(255, 255, 255, 0.25);
  }

  button:hover:not(:disabled) {
    transform: translateY(-2px);
  }

  button:disabled {
    opacity: 0.6;
    cursor: not-allowed;
  }

  .error {
    margin: 0;
    padding: 0.7rem 0.9rem;
    border-radius: 10px;
    font-size: 0.8rem;
    text-align: center;
    color: #ffd2c2;
    background: rgba(220, 70, 40, 0.2);
    border: 1px solid rgba(220, 70, 40, 0.4);
  }


  .aviso,
  .info {
    margin: 0;
    text-align: center;
    font-size: 0.88rem;
    line-height: 1.4;
    color: rgba(255, 255, 255, 0.75);
  }

  .info {
    padding: 0.6rem 0.9rem;
    border-radius: 10px;
    font-size: 0.8rem;
    background: rgba(255, 255, 255, 0.08);
  }

  @media (prefers-reduced-motion: reduce) {
    button,
    input {
      transition: none;
    }
  }
</style>
