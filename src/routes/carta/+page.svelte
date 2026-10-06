<script>
  import { onMount } from 'svelte';
  import { cargarCarta } from '$lib/carta';
  import { leerMesa } from '$lib/invitado';
  import CartaLista from '$lib/components/CartaLista.svelte';

  let grupos = $state([]);
  let cargando = $state(true);
  let error = $state('');

  onMount(async () => {
    try {
      grupos = await cargarCarta(leerMesa()?.restaurantId);
    } catch (e) {
      console.error('Error al cargar la carta:', e?.message ?? e);
      error = 'No pudimos cargar la carta. Revisa tu conexión e intenta de nuevo.';
    } finally {
      cargando = false;
    }
  });
</script>

<main class="screen">
  <div class="glow"></div>

  <header class="titulo">
    <a class="volver" href="/dashboard" aria-label="Volver al dashboard">←</a>
    <h1>La carta</h1>
  </header>

  {#if cargando}
    <p class="aviso">Cargando la carta...</p>
  {:else if error}
    <p class="aviso error" role="alert">{error}</p>
  {:else}
    <CartaLista {grupos} />
  {/if}
</main>

<style>
  .screen {
    position: relative;
    min-height: 100dvh;
    max-width: 430px;
    margin: 0 auto;
    overflow-x: clip; /* clip, no hidden: así la barra sticky sigue funcionando */
    background: linear-gradient(180deg, #1c1c1c 0%, #0b0b0b 100%);
  }

  .glow {
    position: absolute;
    top: 0;
    left: 50%;
    width: 130%;
    height: 260px;
    transform: translateX(-50%);
    background: radial-gradient(
      ellipse at center,
      rgba(232, 112, 26, 0.4) 0%,
      rgba(232, 112, 26, 0.1) 45%,
      transparent 70%
    );
    filter: blur(30px);
    pointer-events: none;
  }

  .titulo {
    position: relative;
    display: flex;
    align-items: center;
    gap: 0.9rem;
    padding: 1.25rem 1.25rem 0.5rem;
  }

  .volver {
    width: 40px;
    height: 40px;
    display: grid;
    place-items: center;
    border-radius: 50%;
    color: white;
    text-decoration: none;
    font-size: 1.2rem;
    background: rgba(255, 255, 255, 0.1);
  }

  .volver:hover,
  .volver:focus-visible {
    background: rgba(255, 255, 255, 0.2);
    outline: none;
  }

  h1 {
    margin: 0;
    font-size: 1.5rem;
    font-weight: 700;
    color: rgba(255, 255, 255, 0.95);
  }

  .aviso {
    margin: 3rem 0;
    text-align: center;
    font-size: 0.9rem;
    color: rgba(255, 255, 255, 0.5);
  }

  .aviso.error {
    color: #ffd2c2;
  }
</style>