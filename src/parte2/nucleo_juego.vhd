-- =============================================================================
-- nucleo_juego: TODA la parte 2 en un solo bloque. Es lo que P3 instancia en
-- el top. Dentro: fsm_juego + cronometro + rom_preguntas + buscador +
-- registro_rosco + reg_letra + comparador + monoestable + marcador + arbitro.
--
--  Entradas (de P3)  : pulsos del teclado/boton, respuesta tecleada, clock
--                      enables y los switches del modo (modo_sw)
--  Salidas a P3      : limpiar_buffer (vacia el buffer de respuesta)
--  Salidas a P1 (VGA/7seg): rosco, letra_actual, fase, segundos, marcador,
--                    solucion y el enunciado (txt_col -> txt_char, 1 ciclo),
--                    y para el 1 contra 1: modo, turno, marcadores de los dos
--                    jugadores y ganador
--  Salidas a audio   : lanzar_audio, audio_ini, audio_len
--
-- MODO 1 CONTRA 1
--   Cada jugador tiene SU rosco, SU marcador, SU cronometro y SU letra actual
--   (estado duplicado: indice 1 = J1, indice 2 = J2). La FSM, el buscador, el
--   comparador, la ROM y el monoestable son UNO y se comparten.
--   El bit 'turno' (0 = J1, 1 = J2) decide:
--     * a que jugador van las escrituras (demultiplexor)
--     * que jugador ven la FSM, el buscador, la ROM y la pantalla (multiplexor)
--   En modo 1 jugador turno vale siempre 0: todo es igual que antes.
--
-- REBOTE (SW1 y SW0 arriba)
--   rebote_posible: hay rebote si el otro jugador sigue en juego y SU letra
--   (la misma posicion del rosco) esta pendiente o pasada.
--   Durante el rebote la FSM activa:
--     al_otro  : cargar_letra / escribir_rosco / inc_acierto van al OTRO
--                jugador; su reg_letra recibe la letra actual (no 'siguiente')
--     ver_otro : pantalla y display muestran al OTRO jugador (el que rebota)
--     pausa_rebote : el monoestable cuenta 10 s (por eso es de 14 bits)
--   La ROM y el comparador siguen con la letra (y el banco de preguntas) del
--   jugador que fallo: el que rebota contesta la pregunta del otro.
--
-- PREGUNTAS: la ROM tiene dos bancos y usa el del jugador del turno
-- (banco = turno): J1 y el modo 1 jugador, preguntas.csv; J2, preguntas_j2.csv.
-- =============================================================================
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.pasapalabra_pkg.all;

entity nucleo_juego is
  generic ( T_INI : natural := T_PARTIDA );   -- segundos de partida (por jugador)
  port ( clk, rst       : in  std_logic;
         ce_1hz         : in  std_logic;
         ce_1khz        : in  std_logic;
         -- de P3 (teclado y botones)
         btn_inicio     : in  std_logic;
         tecla_enter    : in  std_logic;
         tecla_pasar    : in  std_logic;
         respuesta      : in  t_texto;
         limpiar_buffer : out std_logic;
         -- a P1 (VGA y display): siempre el jugador del TURNO
         rosco          : out t_rosco;
         letra_actual   : out unsigned(4 downto 0);
         fase           : out t_fase;
         segundos       : out unsigned(7 downto 0);
         aciertos       : out unsigned(4 downto 0);
         fallos         : out unsigned(4 downto 0);
         solucion       : out t_texto;
         txt_col        : in  unsigned(5 downto 0);
         txt_char       : out t_char;
         -- al audio
         lanzar_audio   : out std_logic;
         audio_ini      : out unsigned(18 downto 0);
         audio_len      : out unsigned(15 downto 0);
         -- modo de juego (al final y con valor por defecto: los testbenches
         -- del modo 1 jugador no los conectan y siguen valiendo)
         modo_sw        : in  t_modo := "00";   -- switches SW1 SW0
         modo           : out t_modo;           -- modo guardado al empezar
         turno          : out std_logic;        -- 0 = J1, 1 = J2 (el que se ve:
                                                 -- en el rebote, el que rebota)
         aciertos_j1, fallos_j1 : out unsigned(4 downto 0);
         aciertos_j2, fallos_j2 : out unsigned(4 downto 0);
         ganador        : out t_ganador );
end entity;

architecture estructural of nucleo_juego is
  signal limpiar_juego, cargar_crono, crono_en, buscar, cargar_letra : std_logic;
  signal escribir_rosco, inc_acierto, inc_fallo, disparo_pausa      : std_logic;
  signal marcar_terminado, cambiar_turno                            : std_logic;
  signal al_otro, ver_otro, pausa_rebote, rebote_posible, turno_vis : std_logic;
  signal duracion     : unsigned(13 downto 0);
  signal estado_otro  : t_estado;
  signal nuevo_estado : t_estado;
  signal pausa_ms     : unsigned(11 downto 0);
  signal iguales, hecho, encontrada, fin_pausa : std_logic;
  signal siguiente, letra : unsigned(4 downto 0);
  signal rosco_i      : t_rosco;
  signal solucion_i   : t_texto;

  -- modo, turno y jugadores terminados
  signal modo_r       : t_modo;
  signal dos_jugadores, turno_r, otro_terminado, fin_tiempo : std_logic;
  signal terminado    : std_logic_vector(1 to 2);

  -- estado duplicado (1 = J1, 2 = J2)
  type t_roscos   is array (1 to 2) of t_rosco;
  type t_letras   is array (1 to 2) of unsigned(4 downto 0);
  type t_segundos is array (1 to 2) of unsigned(7 downto 0);
  signal roscos             : t_roscos;
  signal letras             : t_letras;
  signal segs               : t_segundos;
  signal acis, fals         : t_letras;
  signal fins               : std_logic_vector(1 to 2);
  signal es_turno           : std_logic_vector(1 to 2);  -- es_turno(j) = le toca a j
  signal destino            : std_logic_vector(1 to 2);  -- a quien van las escrituras
  signal d_letra            : unsigned(4 downto 0);
  constant MS_REBOTE        : unsigned(13 downto 0) := to_unsigned(10000, 14);
begin

  -- Modo, turno y terminados ---------------------------------------------------
  -- En INICIO (limpiar_juego = '1') el modo sigue a los switches; al empezar la
  -- partida se queda fijo. SW1 (rebote) solo cuenta si SW0 esta arriba.
  process (clk)
  begin
    if rising_edge(clk) then
      if rst = '1' then
        modo_r    <= "00";
        turno_r   <= '0';
        terminado <= "00";
      elsif limpiar_juego = '1' then
        modo_r    <= (modo_sw(1) and modo_sw(0)) & modo_sw(0);
        turno_r   <= '0';
        terminado <= "00";
      else
        if marcar_terminado = '1' then
          if turno_r = '0' then terminado(1) <= '1'; else terminado(2) <= '1'; end if;
        end if;
        if cambiar_turno = '1' then
          turno_r <= not turno_r;
        end if;
      end if;
    end if;
  end process;

  dos_jugadores  <= modo_r(0);
  es_turno(1)    <= not turno_r;
  es_turno(2)    <= turno_r;
  otro_terminado <= terminado(2) when turno_r = '0' else terminado(1);

  -- Rebote -----------------------------------------------------------------------
  estado_otro    <= roscos(2)(to_integer(letra)) when turno_r = '0' else
                    roscos(1)(to_integer(letra));
  rebote_posible <= '1' when modo_r(1) = '1' and otro_terminado = '0' and
                             (estado_otro = PENDIENTE or estado_otro = PASADA) else '0';
  destino(1)     <= es_turno(1) xor al_otro;
  destino(2)     <= es_turno(2) xor al_otro;
  d_letra        <= letra when al_otro = '1' else siguiente;
  turno_vis      <= turno_r xor ver_otro;
  duracion       <= MS_REBOTE when pausa_rebote = '1' else resize(pausa_ms, 14);

  -- Bloques compartidos --------------------------------------------------------
  u_fsm : entity work.fsm_juego
    port map ( clk => clk, rst => rst,
               btn_inicio => btn_inicio, tecla_enter => tecla_enter,
               tecla_pasar => tecla_pasar, iguales => iguales,
               busqueda_hecha => hecho, encontrada => encontrada,
               fin_tiempo => fin_tiempo, fin_pausa => fin_pausa,
               limpiar_juego => limpiar_juego, cargar_crono => cargar_crono,
               crono_en => crono_en, buscar => buscar,
               cargar_letra => cargar_letra, lanzar_audio => lanzar_audio,
               limpiar_buffer => limpiar_buffer, escribir_rosco => escribir_rosco,
               nuevo_estado => nuevo_estado, inc_acierto => inc_acierto,
               inc_fallo => inc_fallo, disparo_pausa => disparo_pausa,
               pausa_ms => pausa_ms, fase => fase,
               dos_jugadores => dos_jugadores, otro_terminado => otro_terminado,
               marcar_terminado => marcar_terminado, cambiar_turno => cambiar_turno,
               rebote_posible => rebote_posible, al_otro => al_otro,
               ver_otro => ver_otro, pausa_rebote => pausa_rebote );

  u_buscador : entity work.buscador_siguiente
    port map ( clk => clk, rst => rst, buscar => buscar, actual => letra,
               rosco => rosco_i, siguiente => siguiente,
               encontrada => encontrada, hecho => hecho );

  u_rom : entity work.rom_preguntas
    port map ( clk => clk, letra => letra, solucion => solucion_i,
               audio_ini => audio_ini, audio_len => audio_len,
               txt_col => txt_col, txt_char => txt_char,
               banco => turno_r );   -- preguntas del jugador del turno

  u_comp : entity work.comparador_respuesta
    port map ( clk => clk, respuesta => respuesta, solucion => solucion_i,
               iguales => iguales );

  u_pausa : entity work.monoestable
    generic map ( ANCHO => 14 )
    port map ( clk => clk, rst => rst, ce_1khz => ce_1khz,
               disparo => disparo_pausa, duracion => duracion,
               activo => open, fin => fin_pausa );

  -- Estado de cada jugador (las escrituras solo llegan al jugador del turno) ---
  jugadores : for j in 1 to 2 generate
    signal hab, carga, escr, inc_a, inc_f : std_logic;
  begin
    hab   <= crono_en       and es_turno(j);
    carga <= cargar_letra   and destino(j);
    escr  <= escribir_rosco and destino(j);
    inc_a <= inc_acierto    and destino(j);
    inc_f <= inc_fallo      and destino(j);

    u_crono : entity work.cronometro
      generic map ( T_INI => T_INI )
      port map ( clk => clk, rst => rst, ce_1hz => ce_1hz,
                 cargar => cargar_crono, habilitar => hab,
                 segundos => segs(j), fin_tiempo => fins(j) );

    u_letra : entity work.reg_letra
      port map ( clk => clk, rst => rst, limpiar => limpiar_juego,
                 cargar => carga, d => d_letra,
                 q => letras(j) );

    u_rosco : entity work.registro_rosco
      port map ( clk => clk, rst => rst, limpiar => limpiar_juego,
                 escribir => escr, letra => letras(j),
                 nuevo_estado => nuevo_estado, rosco => roscos(j) );

    u_marcador : entity work.marcador
      port map ( clk => clk, rst => rst, limpiar => limpiar_juego,
                 inc_acierto => inc_a,
                 inc_fallo => inc_f,
                 aciertos => acis(j), fallos => fals(j) );
  end generate;

  -- Multiplexores ---------------------------------------------------------------
  -- Lo que usa el juego: el jugador del turno
  letra      <= letras(2) when turno_r = '1' else letras(1);
  rosco_i    <= roscos(2) when turno_r = '1' else roscos(1);
  fin_tiempo <= fins(2)   when turno_r = '1' else fins(1);
  -- Lo que se ve: el jugador del turno, o el que rebota durante el rebote
  rosco      <= roscos(2) when turno_vis = '1' else roscos(1);
  segundos   <= segs(2)   when turno_vis = '1' else segs(1);
  aciertos   <= acis(2)   when turno_vis = '1' else acis(1);
  fallos     <= fals(2)   when turno_vis = '1' else fals(1);

  u_arbitro : entity work.arbitro
    port map ( aciertos_j1 => acis(1), fallos_j1 => fals(1),
               aciertos_j2 => acis(2), fallos_j2 => fals(2),
               ganador => ganador );

  letra_actual <= letra;
  solucion     <= solucion_i;
  modo         <= modo_r;
  turno        <= turno_vis;
  aciertos_j1  <= acis(1);  fallos_j1 <= fals(1);
  aciertos_j2  <= acis(2);  fallos_j2 <= fals(2);
end architecture;
