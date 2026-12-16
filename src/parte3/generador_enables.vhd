-- =============================================================================
-- generador_enables: TODOS los clock enables del proyecto salen de aqui.
--
-- Solo hay un reloj (100 MHz). En lugar de crear relojes lentos (mala practica
-- en FPGA), se generan pulsos de 1 ciclo ("clock enables") cada cierto tiempo:
--   ce_pix  : 1 de cada 4 ciclos  -> 25 MHz (pixel VGA)
--   ce_1khz : 1 de cada 100 000   -> 1 kHz (display, antirrebote, pausas)
--   ce_1hz  : 1 de cada 1000 ce_1khz -> 1 Hz (cronometro)
-- Los genericos permiten acelerar el tiempo en simulacion (tb_sistema).
-- =============================================================================
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

entity generador_enables is
  generic ( DIV_1KHZ : positive := 100_000;   -- ciclos de 100 MHz por ms
            DIV_1HZ  : positive := 1000 );    -- ms por segundo
  port ( clk, rst : in  std_logic;
         ce_pix   : out std_logic;
         ce_1khz  : out std_logic;
         ce_1hz   : out std_logic );
end entity;

architecture rtl of generador_enables is
  signal cnt_pix  : unsigned(1 downto 0) := (others => '0');
  signal cnt_1khz : natural range 0 to DIV_1KHZ-1 := 0;
  signal cnt_1hz  : natural range 0 to DIV_1HZ-1 := 0;
begin
  process (clk)
  begin
    if rising_edge(clk) then
      ce_pix <= '0'; ce_1khz <= '0'; ce_1hz <= '0';
      if rst = '1' then
        cnt_pix <= (others => '0'); cnt_1khz <= 0; cnt_1hz <= 0;
      else
        cnt_pix <= cnt_pix + 1;
        if cnt_pix = 3 then ce_pix <= '1'; end if;
        if cnt_1khz = DIV_1KHZ-1 then
          cnt_1khz <= 0;
          ce_1khz  <= '1';
          if cnt_1hz = DIV_1HZ-1 then
            cnt_1hz <= 0;
            ce_1hz  <= '1';
          else
            cnt_1hz <= cnt_1hz + 1;
          end if;
        else
          cnt_1khz <= cnt_1khz + 1;
        end if;
      end if;
    end if;
  end process;
end architecture;
