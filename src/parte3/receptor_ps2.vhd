-- =============================================================================
-- receptor_ps2: recibe bytes del teclado (protocolo PS/2, como en el tutorial
-- de Digilent). En la Nexys4 DDR el teclado USB se conecta al conector USB HOST;
-- un microcontrolador de la placa (PIC24) lo traduce a PS/2 y nos lo entrega
-- por dos pines: PS2_CLK (F4) y PS2_DATA (B2).
--
-- Trama PS/2 (la genera el teclado, reloj de 10-16,7 kHz):
--   start(0) | d0 d1 d2 d3 d4 d5 d6 d7 (LSB primero) | paridad impar | stop(1)
-- El dato es valido en el FLANCO DE BAJADA de PS2_CLK.
--
--  1) Sincronizar ps2_clk y ps2_data (2 biestables cada uno).
--  2) Filtro: solo se cree un cambio de ps2_clk si dura 8 ciclos (80 ns)
--     seguidos; quita picos y rebotes del cable.
--  3) En cada flanco de bajada filtrado se desplaza un bit.
--  4) Al llegar el bit 11 se comprueban start, stop y paridad. Si todo va bien
--     sale el byte con un pulso 'valido' de 1 ciclo; si no, se descarta.
--  5) Vigilante (timeout): si pasan TIMEOUT ciclos sin flancos con una trama a
--     medias, se descarta (resincroniza si se perdio algun bit).
-- =============================================================================
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

entity receptor_ps2 is
  generic ( TIMEOUT : positive := 200_000 );   -- 2 ms a 100 MHz (>> 1 trama)
  port ( clk, rst : in  std_logic;
         ps2_clk  : in  std_logic;
         ps2_data : in  std_logic;
         dato     : out std_logic_vector(7 downto 0);
         valido   : out std_logic );   -- pulso de 1 ciclo con 'dato' bueno
end entity;

architecture rtl of receptor_ps2 is
  signal clk_s1, clk_s2, dat_s1, dat_s2 : std_logic := '1';
  signal filtro    : std_logic_vector(7 downto 0) := (others => '1');
  signal clk_f, clk_f_ant : std_logic := '1';
  signal trama     : std_logic_vector(10 downto 0) := (others => '0');
  signal nbits     : natural range 0 to 11 := 0;
  signal vigilante : natural range 0 to TIMEOUT := 0;
begin
  process (clk)
    variable t : std_logic_vector(10 downto 0);
    variable par : std_logic;
  begin
    if rising_edge(clk) then
      -- 1) sincronizadores
      clk_s1 <= ps2_clk;  clk_s2 <= clk_s1;
      dat_s1 <= ps2_data; dat_s2 <= dat_s1;
      -- 2) filtro de 8 muestras
      filtro <= filtro(6 downto 0) & clk_s2;
      if filtro = x"FF" then clk_f <= '1';
      elsif filtro = x"00" then clk_f <= '0';
      end if;
      clk_f_ant <= clk_f;

      valido <= '0';
      if rst = '1' then
        nbits <= 0; vigilante <= 0;
      elsif clk_f_ant = '1' and clk_f = '0' then      -- 3) flanco de bajada
        vigilante <= 0;
        t := dat_s2 & trama(10 downto 1);              -- entra por arriba (LSB primero)
        trama <= t;
        if nbits = 10 then                             -- 4) trama completa
          nbits <= 0;
          -- t(0)=start, t(8..1)=dato, t(9)=paridad, t(10)=stop
          par := '0';                                  -- paridad impar: el numero
          for i in 1 to 9 loop                         -- de unos en dato+paridad
            par := par xor t(i);                       -- debe ser impar
          end loop;
          if t(0) = '0' and t(10) = '1' and par = '1' then
            dato   <= t(8 downto 1);
            valido <= '1';
          end if;
        else
          nbits <= nbits + 1;
        end if;
      elsif nbits /= 0 then                            -- 5) vigilante
        if vigilante = TIMEOUT then
          nbits <= 0; vigilante <= 0;
        else
          vigilante <= vigilante + 1;
        end if;
      end if;
    end if;
  end process;
end architecture;
