-- =============================================================================
-- vga_sync: temporizacion VGA 640x480 a 60 Hz.
--
-- Cuenta pixeles (x) y lineas (y) con dos contadores. Avanza un pixel cada
-- pulso de ce_pix (25 MHz, sacado del reloj de 100 MHz con un clock enable).
--
--   Horizontal (en pixeles): 640 visibles + 16 front porch + 96 pulso + 48 back porch = 800
--   Vertical   (en lineas) : 480 visibles + 10 front porch +  2 pulso + 33 back porch = 525
--   25 MHz / (800 * 525) = 59,5 Hz  (el monitor lo acepta como 60 Hz)
--
-- hsync y vsync son activos a nivel bajo. Todas las salidas son registradas,
-- asi que x, y, video_on, hsync y vsync estan alineadas entre si.
-- =============================================================================
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

entity vga_sync is
  port ( clk, rst : in  std_logic;
         ce_pix   : in  std_logic;
         hsync    : out std_logic;
         vsync    : out std_logic;
         video_on : out std_logic;
         x        : out unsigned(9 downto 0);
         y        : out unsigned(9 downto 0) );
end entity;

architecture rtl of vga_sync is
  constant H_VIS : natural := 640;
  constant H_FP  : natural := 16;
  constant H_PUL : natural := 96;
  constant H_BP  : natural := 48;
  constant H_TOT : natural := H_VIS + H_FP + H_PUL + H_BP;   -- 800
  constant V_VIS : natural := 480;
  constant V_FP  : natural := 10;
  constant V_PUL : natural := 2;
  constant V_BP  : natural := 33;
  constant V_TOT : natural := V_VIS + V_FP + V_PUL + V_BP;   -- 525

  signal cx, cy : unsigned(9 downto 0);
begin

  -- Contadores de pixel y de linea
  contadores : process (clk)
  begin
    if rising_edge(clk) then
      if rst = '1' then
        cx <= (others => '0');
        cy <= (others => '0');
      elsif ce_pix = '1' then
        if cx = H_TOT-1 then
          cx <= (others => '0');
          if cy = V_TOT-1 then
            cy <= (others => '0');
          else
            cy <= cy + 1;
          end if;
        else
          cx <= cx + 1;
        end if;
      end if;
    end if;
  end process;

  -- Salidas registradas (1 ciclo despues de los contadores, todas a la vez)
  salidas : process (clk)
  begin
    if rising_edge(clk) then
      if rst = '1' then
        hsync <= '1'; vsync <= '1'; video_on <= '0';
        x <= (others => '0'); y <= (others => '0');
      else
        x <= cx;
        y <= cy;
        if cx >= H_VIS + H_FP and cx < H_VIS + H_FP + H_PUL then
          hsync <= '0';
        else
          hsync <= '1';
        end if;
        if cy >= V_VIS + V_FP and cy < V_VIS + V_FP + V_PUL then
          vsync <= '0';
        else
          vsync <= '1';
        end if;
        if cx < H_VIS and cy < V_VIS then
          video_on <= '1';
        else
          video_on <= '0';
        end if;
      end if;
    end if;
  end process;

end architecture;
