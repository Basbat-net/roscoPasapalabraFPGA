-- =============================================================================
-- monoestable: temporizador de un disparo para las pausas de feedback.
--   disparo  : pulso que carga 'duracion' (en ms) y pone activo a '1'
--   fin      : pulso de 1 ciclo cuando se acaba el tiempo
-- Cuenta con ce_1khz (un pulso por milisegundo).
-- ANCHO = bits de 'duracion' (12 -> hasta 4095 ms; el nucleo usa 14 para los
-- 10 s del rebote).
-- =============================================================================
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

entity monoestable is
  generic ( ANCHO : positive := 12 );
  port ( clk, rst : in  std_logic;
         ce_1khz  : in  std_logic;
         disparo  : in  std_logic;
         duracion : in  unsigned(ANCHO-1 downto 0);   -- en ms
         activo   : out std_logic;
         fin      : out std_logic );
end entity;

architecture rtl of monoestable is
  signal cuenta  : unsigned(ANCHO-1 downto 0);
  signal activo_i : std_logic;
begin
  process (clk)
  begin
    if rising_edge(clk) then
      fin <= '0';                               -- por defecto, fin es un pulso
      if rst = '1' then
        cuenta   <= (others => '0');
        activo_i <= '0';
      elsif disparo = '1' then
        cuenta   <= duracion;
        activo_i <= '1';
      elsif activo_i = '1' and ce_1khz = '1' then
        if cuenta <= 1 then                     -- ultimo milisegundo
          cuenta   <= (others => '0');
          activo_i <= '0';
          fin      <= '1';
        else
          cuenta <= cuenta - 1;
        end if;
      end if;
    end if;
  end process;
  activo <= activo_i;
end architecture;
