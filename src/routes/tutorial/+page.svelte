<script>
  const pasos = [
    {
      titulo: 'Escanea y entra',
      texto: 'Escribe tu nombre para unirte a la mesa. Así tus amigos saben quién pidió cada plato.'
    },
    {
      titulo: 'Mira la carta',
      texto: 'Puedes revisar todos los platos sin comprometerte a pedir nada.'
    },
    {
      titulo: 'Abre o únete a la cuenta compartida',
      texto:
        'Si nadie la abrió, crea la cuenta. Si ya existe, únete: todos pedirán sobre la misma cuenta.'
    },
    {
      titulo: 'Agrega tus platos',
      texto: 'Cada pedido aparece en tiempo real para toda la mesa, con el nombre de quien lo agregó.'
    },
    {
      titulo: 'Pidan y disfruten',
      texto: 'Revisen juntos la cuenta final y listo. Sin esperar al mesero para anotar todo.'
    }
  ];
</script>

<main class="screen">
  <div class="glow"></div>

  <header class="top">
    <a class="volver" href="/dashboard" aria-label="Volver al dashboard">←</a>
    <h1>Cómo funciona</h1>
  </header>

  <ol class="pasos">
    {#each pasos as paso, i}
      <li>
        <span class="num">{i + 1}</span>
        <div>
          <h2>{paso.titulo}</h2>
          <p>{paso.texto}</p>
        </div>
      </li>
    {/each}
  </ol>

  <footer class="pie">
    <a class="boton" href="/dashboard">Entendido</a>
  </footer>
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
    top: 0;
    left: 50%;
    width: 130%;
    height: 30%;
    transform: translateX(-50%);
    background: radial-gradient(
      ellipse at center,
      rgba(232, 112, 26, 0.45) 0%,
      rgba(232, 112, 26, 0.12) 45%,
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
    gap: 1rem;
    padding: 1.5rem 1.5rem 0.5rem;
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
    transition: background 0.2s;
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

  .pasos {
    position: relative;
    z-index: 1;
    flex: 1;
    margin: 0;
    padding: 1.5rem;
    list-style: none;
    display: flex;
    flex-direction: column;
    gap: 1.1rem;
  }

  li {
    display: flex;
    gap: 1rem;
    align-items: flex-start;
  }

  .num {
    flex-shrink: 0;
    width: 34px;
    height: 34px;
    display: grid;
    place-items: center;
    border-radius: 50%;
    font-size: 0.85rem;
    font-weight: 600;
    background: rgba(232, 112, 26, 0.9);
    color: white;
  }

  h2 {
    margin: 0 0 0.25rem;
    font-size: 1rem;
    font-weight: 600;
    color: white;
  }

  li p {
    margin: 0;
    font-size: 0.85rem;
    line-height: 1.5;
    color: rgba(255, 255, 255, 0.6);
  }

  .pie {
    position: relative;
    z-index: 2;
    padding: 1.25rem 1.5rem 2rem;
    border-radius: 28px 28px 0 0;
    background: rgba(255, 255, 255, 0.06);
    border-top: 1px solid rgba(255, 255, 255, 0.12);
    backdrop-filter: blur(24px);
    -webkit-backdrop-filter: blur(24px);
  }

  .boton {
    display: block;
    padding: 1rem;
    border-radius: 12px;
    background: white;
    color: #111;
    text-align: center;
    text-decoration: none;
    font-weight: 600;
    font-size: 0.95rem;
    transition: transform 0.15s;
  }

  .boton:hover,
  .boton:focus-visible {
    transform: translateY(-2px);
    outline: none;
  }

  @media (prefers-reduced-motion: reduce) {
    .boton {
      transition: none;
    }
  }
</style>