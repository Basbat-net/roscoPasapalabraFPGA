-- =============================================================================
-- fsm_juego: maquina de estados del juego (MOORE: las salidas dependen solo
-- del estado actual, nunca de las entradas).
--
-- Escrita en el estilo clasico de 3 procesos:
--   1) registro de estado   (secuencial)
--   2) estado siguiente     (combinacional: estado + entradas)
--   3) salidas              (combinacional: SOLO estado)
--
-- Las salidas que deben durar un unico ciclo (buscar, escribir_rosco,
-- disparo_pausa...) se consiguen con un estado que dura 1 ciclo seguido de un
-- estado de espera (p. ej. ACIERTO -> ACIERTO_ESPERA). Ademas, como la ROM
-- tarda 1 ciclo en dar los datos de la letra nueva, el audio se lanza 2 ciclos
-- despues de cargar la letra (PREGUNTA -> LEER_ROM -> AUDIO). Por eso
-- hay 15 estados aunque el diagrama del documento dibuje 9.
--
-- MODO 1 CONTRA 1 (dos_jugadores = '1'): 5 estados mas. Si dos_jugadores = '0'
-- nunca se entra en ellos y la FSM se comporta exactamente como antes.
--   * TERMINA_JUGADOR (1 ciclo): el jugador del turno ha completado el rosco o
--     se ha quedado sin tiempo -> marcar_terminado. Si el otro ya habia
--     terminado -> FIN; si no -> cambio de turno.
--   * Fallo o pasapalabra -> cambio de turno (si el otro no ha terminado).
--   * Cambio de turno: TURNO (dispara 1 s) -> TURNO_PAUSA -> TURNO_ESPERA
--     (espera BTNC/Intro) -> CAMBIA_TURNO (1 ciclo: cambiar_turno) -> BUSCA.
--     El segundo de pausa evita que un Intro pulsado justo cuando se acaba
--     el tiempo se salte la pantalla de cambio de turno.
--
-- REBOTE (rebote_posible = '1': modo con rebote, el otro sigue en juego y su
-- letra esta sin resolver). Si el jugador del turno falla:
--   FALLO_REB (1 ciclo: marca FALLADA y suma el fallo, como FALLO) -> REBOTE
--   (1 ciclo: vacia el buffer y dispara 10 s) -> REBOTE_RESP, que espera:
--     Intro -> REBOTE_COMP -> REBOTE_DEC --iguales--> REB_CARGA -> REB_ACIERTO
--     espacio, 10 s agotados o respuesta mala -> REB_FALLO (solucion 2 s)
--   REB_CARGA   (1 ciclo): la letra se copia en el reg_letra del OTRO
--   REB_ACIERTO (1 ciclo): ACERTADA y +1 acierto, al OTRO jugador
--   Al acabar (REB_ACIERTO_ESPERA o REB_FALLO_ESPERA) -> CAMBIA_TURNO, sin
--   pantalla de turno: el otro jugador ya esta en el teclado.
--   al_otro  = las escrituras de este estado van al jugador que NO tiene turno
--   ver_otro = la pantalla muestra al jugador que NO tiene turno (el que rebota)
--   Durante el rebote ningun cronometro corre.
--
--  INICIO --btn--> BUSCA -> BUSCA_ESPERA --hecho & encontrada--> PREGUNTA
--                                 |  hecho & no encontrada -> FIN
--  PREGUNTA -> LEER_ROM -> AUDIO -> RESPUESTA
--  RESPUESTA --enter--> COMPROBAR -> DECIDIR --iguales--> ACIERTO
--      |                                   \--no iguales--> FALLO
--      |--pasar--> PASAPALABRA -> BUSCA
--      \--fin_tiempo--> FIN
--  ACIERTO -> ACIERTO_ESPERA --fin_pausa--> BUSCA
--  FALLO   -> FALLO_ESPERA   --fin_pausa--> BUSCA
--  FIN --btn--> INICIO
--  Solo 1 contra 1:
--  BUSCA_ESPERA (no encontrada) / RESPUESTA (fin_tiempo) -> TERMINA_JUGADOR
--  TERMINA_JUGADOR --otro_terminado--> FIN, si no --> TURNO
--  FALLO_ESPERA, PASAPALABRA --otro no terminado--> TURNO
--  TURNO -> TURNO_PAUSA --fin_pausa--> TURNO_ESPERA --btn--> CAMBIA_TURNO -> BUSCA
--  Solo rebote:
--  DECIDIR --no iguales y rebote_posible--> FALLO_REB -> REBOTE -> REBOTE_RESP
--  REBOTE_RESP --enter--> REBOTE_COMP -> REBOTE_DEC --iguales--> REB_CARGA
--      |                                           \--no--> REB_FALLO
--      \--pasar o fin_pausa--> REB_FALLO
--  REB_CARGA -> REB_ACIERTO -> REB_ACIERTO_ESPERA --fin_pausa--> CAMBIA_TURNO
--  REB_FALLO -> REB_FALLO_ESPERA --fin_pausa--> CAMBIA_TURNO
-- =============================================================================
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.pasapalabra_pkg.all;

entity fsm_juego is
  port ( clk, rst        : in  std_logic;
         btn_inicio      : in  std_logic;   -- pulso de BTNC (ya con antirrebote)
         tecla_enter     : in  std_logic;   -- pulso
         tecla_pasar     : in  std_logic;   -- pulso
         iguales         : in  std_logic;   -- del comparador
         busqueda_hecha  : in  std_logic;   -- del buscador
         encontrada      : in  std_logic;   -- del buscador
         fin_tiempo      : in  std_logic;   -- del cronometro (nivel)
         fin_pausa       : in  std_logic;   -- pulso del monoestable
         limpiar_juego   : out std_logic;   -- borra rosco, marcador y letra actual
         cargar_crono    : out std_logic;
         crono_en        : out std_logic;
         buscar          : out std_logic;
         cargar_letra    : out std_logic;   -- guarda 'siguiente' en reg_letra
         lanzar_audio    : out std_logic;
         limpiar_buffer  : out std_logic;
         escribir_rosco  : out std_logic;
         nuevo_estado    : out t_estado;
         inc_acierto     : out std_logic;
         inc_fallo       : out std_logic;
         disparo_pausa   : out std_logic;
         pausa_ms        : out unsigned(11 downto 0);  -- 1000 en acierto, 2000 en fallo
         fase            : out t_fase;                 -- para la VGA
         -- Modo 1 contra 1 (al final y con valor por defecto, para que los
         -- testbenches del modo 1 jugador sigan valiendo sin tocarlos)
         dos_jugadores    : in  std_logic := '0';  -- modo guardado al empezar
         otro_terminado   : in  std_logic := '0';  -- el jugador que espera ya acabo
         marcar_terminado : out std_logic;         -- el jugador del turno acaba
         cambiar_turno    : out std_logic;         -- pulso: pasa el turno
         -- Rebote
         rebote_posible   : in  std_logic := '0';
         al_otro          : out std_logic;         -- escrituras al otro jugador
         ver_otro         : out std_logic;         -- pantalla del otro jugador
         pausa_rebote     : out std_logic );       -- la pausa dura 10 s
end entity;

architecture rtl of fsm_juego is
  type t_est is (INICIO, BUSCA, BUSCA_ESPERA, PREGUNTA, LEER_ROM,
                 AUDIO, RESPUESTA,
                 COMPROBAR, DECIDIR, ACIERTO, ACIERTO_ESPERA,
                 FALLO, FALLO_ESPERA, PASAPALABRA, FIN,
                 -- solo modo 1 contra 1
                 TERMINA_JUGADOR, TURNO, TURNO_PAUSA, TURNO_ESPERA, CAMBIA_TURNO,
                 -- solo rebote
                 FALLO_REB, REBOTE, REBOTE_RESP, REBOTE_COMP, REBOTE_DEC,
                 REB_CARGA, REB_ACIERTO, REB_ACIERTO_ESPERA, REB_FALLO, REB_FALLO_ESPERA);
  signal est, est_sig : t_est;

  constant MS_ACIERTO : unsigned(11 downto 0) := to_unsigned(1000, 12);
  constant MS_FALLO   : unsigned(11 downto 0) := to_unsigned(2000, 12);
  constant MS_TURNO   : unsigned(11 downto 0) := to_unsigned(1000, 12);
begin

  -- 1) Registro de estado ------------------------------------------------------
  registro : process (clk)
  begin
    if rising_edge(clk) then
      if rst = '1' then
        est <= INICIO;
      else
        est <= est_sig;
      end if;
    end if;
  end process;

  -- 2) Estado siguiente --------------------------------------------------------
  siguiente : process (est, btn_inicio, tecla_enter, tecla_pasar, iguales,
                       busqueda_hecha, encontrada, fin_tiempo, fin_pausa,
                       dos_jugadores, otro_terminado, rebote_posible)
  begin
    est_sig <= est;                       -- por defecto, se queda donde esta
    case est is
      when INICIO =>
        if btn_inicio = '1' then est_sig <= BUSCA; end if;

      when BUSCA =>                    -- dura 1 ciclo: lanza la busqueda
        est_sig <= BUSCA_ESPERA;

      when BUSCA_ESPERA =>
        if busqueda_hecha = '1' then
          if encontrada = '1'    then est_sig <= PREGUNTA;
          elsif dos_jugadores = '1' then est_sig <= TERMINA_JUGADOR;
          else                        est_sig <= FIN;    -- rosco completo
          end if;
        end if;

      when PREGUNTA =>                    -- dura 1 ciclo: carga la letra
        est_sig <= LEER_ROM;

      when LEER_ROM =>                    -- 1 ciclo: la ROM lee la letra nueva
        est_sig <= AUDIO;

      when AUDIO =>                -- 1 ciclo: audio_ini/len ya son validos
        est_sig <= RESPUESTA;

      when RESPUESTA =>
        if fin_tiempo = '1' then          -- el tiempo manda sobre las teclas
          if dos_jugadores = '1' then est_sig <= TERMINA_JUGADOR;
          else                        est_sig <= FIN;
          end if;
        elsif tecla_enter = '1' then
          est_sig <= COMPROBAR;
        elsif tecla_pasar = '1' then
          est_sig <= PASAPALABRA;
        end if;

      when COMPROBAR =>                   -- espera la latencia del comparador
        est_sig <= DECIDIR;

      when DECIDIR =>
        if iguales = '1'           then est_sig <= ACIERTO;
        elsif rebote_posible = '1' then est_sig <= FALLO_REB;
        else                            est_sig <= FALLO;
        end if;

      when ACIERTO =>                     -- dura 1 ciclo
        est_sig <= ACIERTO_ESPERA;
      when ACIERTO_ESPERA =>
        if fin_pausa = '1' then est_sig <= BUSCA; end if;

      when FALLO =>                       -- dura 1 ciclo
        est_sig <= FALLO_ESPERA;
      when FALLO_ESPERA =>
        if fin_pausa = '1' then
          if dos_jugadores = '1' and otro_terminado = '0' then est_sig <= TURNO;
          else                                                  est_sig <= BUSCA;
          end if;
        end if;

      when PASAPALABRA =>                 -- dura 1 ciclo
        if dos_jugadores = '1' and otro_terminado = '0' then est_sig <= TURNO;
        else                                                  est_sig <= BUSCA;
        end if;

      when FIN =>
        if btn_inicio = '1' then est_sig <= INICIO; end if;

      -- Solo modo 1 contra 1 --------------------------------------------------
      when TERMINA_JUGADOR =>             -- dura 1 ciclo
        if otro_terminado = '1' then est_sig <= FIN;
        else                         est_sig <= TURNO;
        end if;

      when TURNO =>                       -- dura 1 ciclo: dispara la pausa
        est_sig <= TURNO_PAUSA;
      when TURNO_PAUSA =>
        if fin_pausa = '1' then est_sig <= TURNO_ESPERA; end if;
      when TURNO_ESPERA =>
        if btn_inicio = '1' then est_sig <= CAMBIA_TURNO; end if;

      when CAMBIA_TURNO =>                -- dura 1 ciclo
        est_sig <= BUSCA;

      -- Solo rebote -----------------------------------------------------------
      when FALLO_REB =>                   -- 1 ciclo: marca el fallo
        est_sig <= REBOTE;
      when REBOTE =>                      -- 1 ciclo: dispara los 10 s
        est_sig <= REBOTE_RESP;
      when REBOTE_RESP =>
        if tecla_enter = '1' then
          est_sig <= REBOTE_COMP;
        elsif tecla_pasar = '1' or fin_pausa = '1' then
          est_sig <= REB_FALLO;
        end if;
      when REBOTE_COMP =>                 -- latencia del comparador
        est_sig <= REBOTE_DEC;
      when REBOTE_DEC =>
        if iguales = '1' then est_sig <= REB_CARGA;
        else                  est_sig <= REB_FALLO;
        end if;
      when REB_CARGA =>                   -- 1 ciclo
        est_sig <= REB_ACIERTO;
      when REB_ACIERTO =>                 -- 1 ciclo
        est_sig <= REB_ACIERTO_ESPERA;
      when REB_ACIERTO_ESPERA =>
        if fin_pausa = '1' then est_sig <= CAMBIA_TURNO; end if;
      when REB_FALLO =>                   -- 1 ciclo
        est_sig <= REB_FALLO_ESPERA;
      when REB_FALLO_ESPERA =>
        if fin_pausa = '1' then est_sig <= CAMBIA_TURNO; end if;
    end case;
  end process;

  -- 3) Salidas (solo dependen del estado: Moore) --------------------------------
  salidas : process (est)
  begin
    -- valores por defecto: todo a 0
    limpiar_juego  <= '0';  cargar_crono   <= '0';  crono_en      <= '0';
    buscar         <= '0';  cargar_letra   <= '0';  lanzar_audio  <= '0';
    limpiar_buffer <= '0';  escribir_rosco <= '0';  nuevo_estado  <= PENDIENTE;
    inc_acierto    <= '0';  inc_fallo      <= '0';  disparo_pausa <= '0';
    pausa_ms       <= (others => '0');
    fase           <= F_JUEGO;
    marcar_terminado <= '0';  cambiar_turno <= '0';
    al_otro <= '0';  ver_otro <= '0';  pausa_rebote <= '0';

    case est is
      when INICIO =>
        limpiar_juego <= '1'; cargar_crono <= '1'; limpiar_buffer <= '1';
        fase <= F_INICIO;

      when BUSCA =>
        buscar <= '1';

      when BUSCA_ESPERA =>
        null;

      when PREGUNTA =>
        cargar_letra <= '1'; limpiar_buffer <= '1'; crono_en <= '1';

      when AUDIO =>
        lanzar_audio <= '1'; crono_en <= '1';

      when LEER_ROM | RESPUESTA | COMPROBAR | DECIDIR =>
        crono_en <= '1';

      when ACIERTO =>
        escribir_rosco <= '1'; nuevo_estado <= ACERTADA; inc_acierto <= '1';
        disparo_pausa <= '1'; pausa_ms <= MS_ACIERTO; fase <= F_ACIERTO;
      when ACIERTO_ESPERA =>
        pausa_ms <= MS_ACIERTO; fase <= F_ACIERTO;

      when FALLO =>
        escribir_rosco <= '1'; nuevo_estado <= FALLADA; inc_fallo <= '1';
        disparo_pausa <= '1'; pausa_ms <= MS_FALLO; fase <= F_FALLO;
      when FALLO_ESPERA =>
        pausa_ms <= MS_FALLO; fase <= F_FALLO;

      when PASAPALABRA =>
        escribir_rosco <= '1'; nuevo_estado <= PASADA;

      when FIN =>
        fase <= F_FIN;

      when TERMINA_JUGADOR =>
        marcar_terminado <= '1'; fase <= F_TURNO;
      when TURNO =>
        disparo_pausa <= '1'; pausa_ms <= MS_TURNO; fase <= F_TURNO;
      when TURNO_PAUSA =>
        pausa_ms <= MS_TURNO; fase <= F_TURNO;
      when TURNO_ESPERA =>
        fase <= F_TURNO;
      when CAMBIA_TURNO =>
        cambiar_turno <= '1'; limpiar_buffer <= '1'; fase <= F_TURNO;

      when FALLO_REB =>                   -- como FALLO, pero sin pausa
        escribir_rosco <= '1'; nuevo_estado <= FALLADA; inc_fallo <= '1';
        fase <= F_REBOTE; ver_otro <= '1';
      when REBOTE =>
        limpiar_buffer <= '1'; disparo_pausa <= '1'; pausa_rebote <= '1';
        fase <= F_REBOTE; ver_otro <= '1';
      when REBOTE_RESP | REBOTE_COMP | REBOTE_DEC =>
        pausa_rebote <= '1'; fase <= F_REBOTE; ver_otro <= '1';
      when REB_CARGA =>
        cargar_letra <= '1'; al_otro <= '1'; fase <= F_REBOTE; ver_otro <= '1';
      when REB_ACIERTO =>
        escribir_rosco <= '1'; nuevo_estado <= ACERTADA; inc_acierto <= '1'; al_otro <= '1';
        disparo_pausa <= '1'; pausa_ms <= MS_ACIERTO; fase <= F_ACIERTO; ver_otro <= '1';
      when REB_ACIERTO_ESPERA =>
        pausa_ms <= MS_ACIERTO; fase <= F_ACIERTO; ver_otro <= '1';
      when REB_FALLO =>
        disparo_pausa <= '1'; pausa_ms <= MS_FALLO; fase <= F_FALLO; ver_otro <= '1';
      when REB_FALLO_ESPERA =>
        pausa_ms <= MS_FALLO; fase <= F_FALLO; ver_otro <= '1';
    end case;
  end process;

end architecture;
