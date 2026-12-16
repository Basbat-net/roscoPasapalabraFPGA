-- =============================================================================
-- entrada_jugador: TODA la parte 3 de entrada en un bloque (lo que el top
-- conecta al nucleo_juego).
--
--   PS2_CLK/DATA -> receptor_ps2 -> decodificador_teclado --\
--                                                             OR -> buffer_respuesta -> respuesta
--   UART_TXD_IN  -> receptor_uart -> decodificador_uart ----/      \-> enter / pasar
--   BTNC         -> antirrebote ---------------------------------------> btn_inicio
--
-- Teclado y UART funcionan A LA VEZ: el plan B esta siempre disponible sin
-- tocar nada (si el teclado falla en el laboratorio, se juega desde el PC).
--
-- Detalles de jugabilidad:
--   * btn_inicio = BTNC o Intro. La FSM solo mira btn_inicio en INICIO y FIN,
--     asi que se puede empezar/reiniciar la partida con Intro sin boton.
--   * tecla_enter solo llega a la FSM si el buffer NO esta vacio: un Intro sin
--     haber escrito nada no cuenta como fallo.
-- =============================================================================
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.pasapalabra_pkg.all;

entity entrada_jugador is
  generic ( CLK_HZ     : positive := 100_000_000;
            BAUD       : positive := 115_200;
            PS2_TIMEOUT: positive := 200_000 );
  port ( clk, rst       : in  std_logic;
         ce_1khz        : in  std_logic;
         ps2_clk        : in  std_logic;
         ps2_data       : in  std_logic;
         uart_rx        : in  std_logic;
         btnc           : in  std_logic;
         limpiar_buffer : in  std_logic;   -- de la FSM
         btn_inicio     : out std_logic;   -- al nucleo
         tecla_enter    : out std_logic;
         tecla_pasar    : out std_logic;
         respuesta      : out t_texto;
         -- depuracion (LEDs)
         ultimo_ps2     : out std_logic_vector(7 downto 0);
         actividad_ps2  : out std_logic;
         actividad_uart : out std_logic;
         longitud       : out unsigned(4 downto 0) );
end entity;

architecture estructural of entrada_jugador is
  signal ps2_dato, uart_dato : std_logic_vector(7 downto 0);
  signal ps2_valido, uart_valido : std_logic;
  signal k_letra_v, k_enter, k_pasar, k_borrar : std_logic;
  signal u_letra_v, u_enter, u_pasar, u_borrar : std_logic;
  signal k_letra, u_letra, letra : t_char;
  signal nueva_letra, borrar, enter, vacio, boton : std_logic;
  signal ult : std_logic_vector(7 downto 0) := (others => '0');
  signal tog_ps2, tog_uart : std_logic := '0';
begin
  u_ps2 : entity work.receptor_ps2
    generic map ( TIMEOUT => PS2_TIMEOUT )
    port map ( clk => clk, rst => rst, ps2_clk => ps2_clk, ps2_data => ps2_data,
               dato => ps2_dato, valido => ps2_valido );

  u_dec_ps2 : entity work.decodificador_teclado
    port map ( clk => clk, rst => rst, dato => ps2_dato, valido => ps2_valido,
               nueva_letra => k_letra_v, letra => k_letra, enter => k_enter,
               pasar => k_pasar, borrar => k_borrar );

  u_uart : entity work.receptor_uart
    generic map ( CLK_HZ => CLK_HZ, BAUD => BAUD )
    port map ( clk => clk, rst => rst, rx => uart_rx,
               dato => uart_dato, valido => uart_valido );

  u_dec_uart : entity work.decodificador_uart
    port map ( clk => clk, rst => rst, dato => uart_dato, valido => uart_valido,
               nueva_letra => u_letra_v, letra => u_letra, enter => u_enter,
               pasar => u_pasar, borrar => u_borrar );

  -- Mezcla de las dos fuentes (si coincidieran en el mismo ciclo, gana el teclado)
  nueva_letra <= k_letra_v or u_letra_v;
  letra       <= k_letra when k_letra_v = '1' else u_letra;
  borrar      <= k_borrar or u_borrar;
  enter       <= k_enter or u_enter;

  u_buffer : entity work.buffer_respuesta
    port map ( clk => clk, rst => rst, limpiar => limpiar_buffer,
               nueva_letra => nueva_letra, letra => letra, borrar => borrar,
               respuesta => respuesta, vacio => vacio, longitud => longitud );

  u_boton : entity work.antirrebote
    port map ( clk => clk, rst => rst, ce_1khz => ce_1khz,
               entrada => btnc, pulso => boton );

  btn_inicio  <= boton or enter;
  tecla_enter <= enter and not vacio;
  tecla_pasar <= k_pasar or u_pasar;

  -- Depuracion: ultimo byte PS/2 y LEDs que cambian con cada byte recibido
  process (clk)
  begin
    if rising_edge(clk) then
      if ps2_valido = '1' then ult <= ps2_dato; tog_ps2 <= not tog_ps2; end if;
      if uart_valido = '1' then tog_uart <= not tog_uart; end if;
    end if;
  end process;
  ultimo_ps2     <= ult;
  actividad_ps2  <= tog_ps2;
  actividad_uart <= tog_uart;
end architecture;
