-- =============================================================================
-- decodificador_uart: PLAN B. Convierte los caracteres ASCII que llegan del
-- terminal del PC (PuTTY, Tera Term...) en las mismas ordenes que el teclado.
--   'A'..'Z' y 'a'..'z'        -> letra en mayuscula
--   Ñ: '~', Latin-1 (D1/F1) o UTF-8 (C3 91 / C3 B1) -> x"D1"
--   CR (0D) o LF (0A)          -> enter  (un LF justo despues de CR se ignora)
--   espacio (20)               -> pasar
--   BS (08) o DEL (7F)         -> borrar
-- =============================================================================
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.pasapalabra_pkg.all;

entity decodificador_uart is
  port ( clk, rst    : in  std_logic;
         dato        : in  std_logic_vector(7 downto 0);
         valido      : in  std_logic;
         nueva_letra : out std_logic;
         letra       : out t_char;
         enter       : out std_logic;
         pasar       : out std_logic;
         borrar      : out std_logic );
end entity;

architecture rtl of decodificador_uart is
  signal previo_c3 : std_logic := '0';   -- primer byte de una Ñ en UTF-8
  signal previo_cr : std_logic := '0';   -- el byte anterior fue CR
begin
  process (clk)
    variable d : unsigned(7 downto 0);
  begin
    if rising_edge(clk) then
      nueva_letra <= '0'; enter <= '0'; pasar <= '0'; borrar <= '0';
      if rst = '1' then
        previo_c3 <= '0'; previo_cr <= '0'; letra <= x"00";
      elsif valido = '1' then
        d := unsigned(dato);
        previo_c3 <= '0'; previo_cr <= '0';
        if previo_c3 = '1' and (dato = x"91" or dato = x"B1") then
          letra <= CHAR_ENIE; nueva_letra <= '1';
        elsif d >= x"41" and d <= x"5A" then             -- A..Z
          letra <= dato; nueva_letra <= '1';
        elsif d >= x"61" and d <= x"7A" then             -- a..z -> A..Z
          letra <= std_logic_vector(d - 32); nueva_letra <= '1';
        elsif dato = x"7E" or dato = x"D1" or dato = x"F1" then
          letra <= CHAR_ENIE; nueva_letra <= '1';
        elsif dato = x"C3" then
          previo_c3 <= '1';
        elsif dato = x"0D" then
          enter <= '1'; previo_cr <= '1';
        elsif dato = x"0A" then
          if previo_cr = '0' then enter <= '1'; end if;
        elsif dato = x"20" then
          pasar <= '1';
        elsif dato = x"08" or dato = x"7F" then
          borrar <= '1';
        end if;
      end if;
    end if;
  end process;
end architecture;
