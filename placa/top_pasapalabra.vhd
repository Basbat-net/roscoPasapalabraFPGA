-- =============================================================================
-- top_pasapalabra: el juego COMPLETO. Une las tres partes:
--
--                   +------------------+   btn_inicio, enter, pasar, respuesta
--  BTNC, PS2,  ---> | entrada_jugador  | ------------------------------+
--  UART_TXD_IN      |     (P3)         | <-- limpiar_buffer --+        |
--                   +------------------+                      |        v
--                                                         +---------------------+
--  generador_enables (P3): ce_pix, ce_1khz, ce_1hz -----> |  nucleo_juego (P2)  |
--                                                         +---------------------+
--                                   rosco, letra, fase, tiempo,   |  ^ txt_col
--                                   marcador, solucion, txt_char  v  | (enunciado)
--                   +-----------+   +------------------+   +-------------+
--   VGA  <--------- | vga_sync  |-->| renderizador_vga |   | display_7seg| --> AN, SEG
--                   +-----------+   |      (P1)        |   |    (P1)     |
--                                   +------------------+   +-------------+
--
-- Reset: CPU_RESETN (activo a nivel bajo) -> invertido y sincronizado.
-- LEDs de depuracion (muy utiles en el laboratorio):
--   LED7..0  : ultimo byte recibido del teclado PS/2 (make/break code)
--   LED12..8 : letras escritas en el buffer de respuesta (0..16)
--   LED13    : cambia con cada byte del teclado
--   LED14    : cambia con cada byte de la UART (plan B)
--   LED15    : partida en marcha (fase distinta de INICIO y FIN)
-- Modos de juego: SW0 = 2 jugadores (1 contra 1), SW1 = rebote (con SW0).
-- Se leen en la pantalla de inicio y se guardan al empezar la partida.
-- Los switches son lentos y solo se miran en INICIO, pero se pasan por 2
-- biestables para no meter una entrada asincrona en la logica.
-- En 1 contra 1 el digito 4 del display muestra el jugador del turno.
-- El audio (fase 3 del plan) no esta: lanzar_audio, audio_ini y audio_len
-- quedan sin conectar hasta que exista el bloque de audio.
-- =============================================================================
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.pasapalabra_pkg.all;

entity top_pasapalabra is
  generic ( DIV_1KHZ    : positive := 100_000;   -- se reducen en simulacion
            DIV_1HZ     : positive := 1000;
            BAUD        : positive := 115_200;
            PS2_TIMEOUT : positive := 200_000;
            T_INI       : natural  := T_PARTIDA );
  port ( CLK100MHZ   : in  std_logic;
         CPU_RESETN  : in  std_logic;
         BTNC        : in  std_logic;
         SW          : in  std_logic_vector(1 downto 0) := "00";  -- modo de juego
         PS2_CLK     : in  std_logic;
         PS2_DATA    : in  std_logic;
         UART_TXD_IN : in  std_logic;    -- lo que transmite el PC (plan B)
         VGA_R, VGA_G, VGA_B : out std_logic_vector(3 downto 0);
         VGA_HS, VGA_VS      : out std_logic;
         AN          : out std_logic_vector(7 downto 0);
         SEG         : out std_logic_vector(6 downto 0);   -- CA..CG
         DP          : out std_logic;
         LED         : out std_logic_vector(15 downto 0) );
end entity;

architecture estructural of top_pasapalabra is
  signal clk : std_logic;
  signal rst, rst_s1 : std_logic := '1';
  signal ce_pix, ce_1khz, ce_1hz : std_logic;

  -- entrada_jugador <-> nucleo
  signal btn_inicio, tecla_enter, tecla_pasar, limpiar_buffer : std_logic;
  signal respuesta : t_texto;

  -- nucleo -> VGA / 7 segmentos
  signal rosco     : t_rosco;
  signal letra     : unsigned(4 downto 0);
  signal fase      : t_fase;
  signal segundos  : unsigned(7 downto 0);
  signal aciertos, fallos : unsigned(4 downto 0);
  signal solucion  : t_texto;
  signal txt_col   : unsigned(5 downto 0);
  signal txt_char  : t_char;

  -- modos de juego
  signal sw_s1, sw_s2 : std_logic_vector(1 downto 0) := "00";
  signal modo    : t_modo;
  signal turno   : std_logic;
  signal a1, f1, a2, f2 : unsigned(4 downto 0);
  signal ganador : t_ganador;
  signal jugador : unsigned(1 downto 0);

  -- VGA
  signal hsync, vsync, video_on : std_logic;
  signal x, y : unsigned(9 downto 0);

  -- depuracion
  signal ultimo_ps2 : std_logic_vector(7 downto 0);
  signal act_ps2, act_uart : std_logic;
  signal longitud : unsigned(4 downto 0);
begin
  clk <= CLK100MHZ;

  -- Reset sincronizado (2 biestables)
  process (clk)
  begin
    if rising_edge(clk) then
      rst_s1 <= not CPU_RESETN;
      rst    <= rst_s1;
      sw_s1  <= SW;                -- sincronizador de los switches
      sw_s2  <= sw_s1;
    end if;
  end process;

  u_enables : entity work.generador_enables
    generic map ( DIV_1KHZ => DIV_1KHZ, DIV_1HZ => DIV_1HZ )
    port map ( clk => clk, rst => rst, ce_pix => ce_pix,
               ce_1khz => ce_1khz, ce_1hz => ce_1hz );

  -- PARTE 3: teclado, UART, boton y buffer de respuesta
  u_entrada : entity work.entrada_jugador
    generic map ( CLK_HZ => 100_000_000, BAUD => BAUD, PS2_TIMEOUT => PS2_TIMEOUT )
    port map ( clk => clk, rst => rst, ce_1khz => ce_1khz,
               ps2_clk => PS2_CLK, ps2_data => PS2_DATA, uart_rx => UART_TXD_IN,
               btnc => BTNC, limpiar_buffer => limpiar_buffer,
               btn_inicio => btn_inicio, tecla_enter => tecla_enter,
               tecla_pasar => tecla_pasar, respuesta => respuesta,
               ultimo_ps2 => ultimo_ps2, actividad_ps2 => act_ps2,
               actividad_uart => act_uart, longitud => longitud );

  -- PARTE 2: el juego
  u_nucleo : entity work.nucleo_juego
    generic map ( T_INI => T_INI )
    port map ( clk => clk, rst => rst, ce_1hz => ce_1hz, ce_1khz => ce_1khz,
               btn_inicio => btn_inicio, tecla_enter => tecla_enter,
               tecla_pasar => tecla_pasar, respuesta => respuesta,
               limpiar_buffer => limpiar_buffer,
               rosco => rosco, letra_actual => letra, fase => fase,
               segundos => segundos, aciertos => aciertos, fallos => fallos,
               solucion => solucion, txt_col => txt_col, txt_char => txt_char,
               lanzar_audio => open, audio_ini => open, audio_len => open,
               modo_sw => sw_s2, modo => modo, turno => turno,
               aciertos_j1 => a1, fallos_j1 => f1, aciertos_j2 => a2, fallos_j2 => f2,
               ganador => ganador );

  -- PARTE 1: pantalla y display
  u_sync : entity work.vga_sync
    port map ( clk => clk, rst => rst, ce_pix => ce_pix, hsync => hsync,
               vsync => vsync, video_on => video_on, x => x, y => y );

  u_vga : entity work.renderizador_vga
    port map ( clk => clk, ce_pix => ce_pix, hsync_in => hsync, vsync_in => vsync,
               video_on => video_on, x => x, y => y, rosco => rosco,
               letra_actual => letra, fase => fase, segundos => segundos,
               aciertos => aciertos, fallos => fallos, respuesta => respuesta,
               solucion => solucion, txt_col => txt_col, txt_char => txt_char,
               vga_r => VGA_R, vga_g => VGA_G, vga_b => VGA_B,
               vga_hs => VGA_HS, vga_vs => VGA_VS,
               modo => modo, turno => turno,
               aciertos_j1 => a1, fallos_j1 => f1, aciertos_j2 => a2, fallos_j2 => f2,
               ganador => ganador );

  u_7seg : entity work.display_7seg
    port map ( clk => clk, rst => rst, ce_1khz => ce_1khz, segundos => segundos,
               aciertos => aciertos, fallos => fallos, an => AN, seg => SEG,
               jugador => jugador );

  -- Digito 4: jugador del turno en 1 contra 1 mientras se juega; apagado si no
  jugador <= "00" when modo(0) = '0' or fase = F_INICIO or fase = F_FIN else
             "10" when turno = '1' else
             "01";
  DP <= '1';

  LED(7 downto 0)  <= ultimo_ps2;
  LED(12 downto 8) <= std_logic_vector(longitud);
  LED(13)          <= act_ps2;
  LED(14)          <= act_uart;
  LED(15)          <= '0' when fase = F_INICIO or fase = F_FIN else '1';
end architecture;
