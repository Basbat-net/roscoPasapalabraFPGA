-- =============================================================================
-- buffer_respuesta: guarda lo que escribe el jugador (hasta 16 caracteres).
-- Las posiciones sin usar valen x"00", igual que las soluciones de la ROM, asi
-- el comparador de la parte 2 puede comparar los 128 bits de golpe.
--   nueva_letra : escribe 'letra' en la siguiente posicion (si cabe)
--   borrar      : quita la ultima letra (la pone a x"00")
--   limpiar     : lo vacia entero (lo pide la FSM al empezar cada pregunta)
-- Caracter 0 en los bits 127..120 (convenio t_texto del pasapalabra_pkg).
-- =============================================================================
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.pasapalabra_pkg.all;

entity buffer_respuesta is
  port ( clk, rst    : in  std_logic;
         limpiar     : in  std_logic;
         nueva_letra : in  std_logic;
         letra       : in  t_char;
         borrar      : in  std_logic;
         respuesta   : out t_texto;
         vacio       : out std_logic;
         longitud    : out unsigned(4 downto 0) );   -- 0..16
end entity;

architecture rtl of buffer_respuesta is
  type t_chars is array (0 to LONG_RESP-1) of t_char;
  signal chars : t_chars := (others => x"00");
  signal pos   : natural range 0 to LONG_RESP := 0;   -- siguiente hueco libre
begin
  process (clk)
  begin
    if rising_edge(clk) then
      if rst = '1' or limpiar = '1' then
        chars <= (others => x"00");
        pos   <= 0;
      elsif nueva_letra = '1' then
        if pos < LONG_RESP then              -- si esta lleno, se ignora
          chars(pos) <= letra;
          pos <= pos + 1;
        end if;
      elsif borrar = '1' then
        if pos > 0 then
          chars(pos-1) <= x"00";
          pos <= pos - 1;
        end if;
      end if;
    end if;
  end process;

  gen : for i in 0 to LONG_RESP-1 generate
    respuesta(respuesta'high - 8*i downto respuesta'high - 8*i - 7) <= chars(i);
  end generate;

  vacio    <= '1' when pos = 0 else '0';
  longitud <= to_unsigned(pos, 5);
end architecture;
