-- =============================================================================
-- antirrebote: limpia un pulsador y da UN pulso de 1 ciclo al pulsarlo.
--
--  1) Sincronizador de 2 biestables (la entrada es asincrona: evita metaestabilidad)
--  2) La entrada debe estar estable ESTABLE_MS milisegundos seguidos (rebotes
--     de un pulsador: ~1-5 ms) antes de aceptar el nuevo valor.
--  3) Detector de flanco de subida -> pulso.
-- =============================================================================
library ieee;
use ieee.std_logic_1164.all;

entity antirrebote is
  generic ( ESTABLE_MS : positive := 10 );
  port ( clk, rst : in  std_logic;
         ce_1khz  : in  std_logic;
         entrada  : in  std_logic;    -- pulsador (activo a nivel alto)
         pulso    : out std_logic );  -- 1 ciclo al pulsar
end entity;

architecture rtl of antirrebote is
  signal s1, s2   : std_logic := '0';
  signal estable  : std_logic := '0';
  signal estable_ant : std_logic := '0';
  signal cuenta   : natural range 0 to ESTABLE_MS := 0;
begin
  process (clk)
  begin
    if rising_edge(clk) then
      s1 <= entrada;
      s2 <= s1;
      estable_ant <= estable;
      if rst = '1' then
        estable <= '0'; estable_ant <= '0'; cuenta <= 0;
      elsif s2 = estable then
        cuenta <= 0;                       -- no hay cambio: nada que contar
      elsif ce_1khz = '1' then
        if cuenta = ESTABLE_MS-1 then      -- distinto durante ESTABLE_MS ms
          estable <= s2;
          cuenta  <= 0;
        else
          cuenta <= cuenta + 1;
        end if;
      end if;
    end if;
  end process;

  pulso <= estable and not estable_ant;
end architecture;
