-- =============================================================================
-- comparador_respuesta: iguales = '1' si los 16 caracteres coinciden.
-- La salida esta registrada (1 ciclo de latencia) para no alargar el camino
-- critico: comparar 128 bits es un arbol de LUT bastante profundo.
-- =============================================================================
library ieee;
use ieee.std_logic_1164.all;
use work.pasapalabra_pkg.all;

entity comparador_respuesta is
  port ( clk       : in  std_logic;
         respuesta : in  t_texto;
         solucion  : in  t_texto;
         iguales   : out std_logic );
end entity;

architecture rtl of comparador_respuesta is
begin
  process (clk)
  begin
    if rising_edge(clk) then
      if respuesta = solucion then
        iguales <= '1';
      else
        iguales <= '0';
      end if;
    end if;
  end process;
end architecture;
