<script>
  // Panel inferior (bottom sheet). Se muestra solo mientras exista en el DOM:
  // {#if abierto}<Hoja titulo="..." onclose={...}>contenido</Hoja>{/if}
  let { titulo, onclose, children } = $props();

  // Bloquea el scroll de fondo mientras está abierta
  $effect(() => {
    document.body.style.overflow = 'hidden';
    return () => {
      document.body.style.overflow = '';
    };
  });
</script>

<svelte:window onkeydown={(e) => e.key === 'Escape' && onclose()} />

<button class="velo" aria-label="Cerrar" onclick={onclose}></button>

<div class="hoja" role="dialog" aria-modal="true" aria-label={titulo}>
  <div class="agarre"></div>
  {@render children()}
</div>

<style>
  .velo {
    position: fixed;
    inset: 0;
    z-index: 30;
    border: none;
    background: rgba(0, 0, 0, 0.6);
    cursor: pointer;
  }

  .hoja {
    position: fixed;
    z-index: 31;
    left: 50%;
    bottom: 0;
    transform: translateX(-50%);
    width: 100%;
    max-width: 430px;
    max-height: 85dvh;
    overflow-y: auto;
    border-radius: 28px 28px 0 0;
    background: #1a1a1a;
    border-top: 1px solid rgba(255, 255, 255, 0.15);
    animation: subir 0.25s ease-out;
  }

  .agarre {
    width: 40px;
    height: 4px;
    margin: 0.7rem auto;
    border-radius: 999px;
    background: rgba(255, 255, 255, 0.25);
  }

  @keyframes subir {
    from {
      transform: translate(-50%, 100%);
    }
    to {
      transform: translate(-50%, 0);
    }
  }

  @media (prefers-reduced-motion: reduce) {
    .hoja {
      animation: none;
    }
  }
</style>