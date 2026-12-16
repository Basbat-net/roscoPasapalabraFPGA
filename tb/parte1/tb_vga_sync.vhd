-- =============================================================================
-- tb_vga_sync: comprueba la temporizacion 640x480@60 durante un cuadro entero.
--   * hsync: periodo de 800 pixeles y pulso de 96
--   * vsync: periodo de 525 lineas y pulso de 2
--   * video_on: 640 x 480 = 307.200 pixeles por cuadro
--   * x, y: van de 0 a 799 y de 0 a 524
-- =============================================================================
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

entity tb_vga_sync is
end entity;

architecture sim of tb_vga_sync is
  signal clk      : std_logic := '0';
  signal rst      : std_logic := '1';
  signal ce_pix   : std_logic := '0';
  signal hsync, vsync, video_on : std_logic;
  signal x, y     : unsigned(9 downto 0);
  signal fin      : boolean := false;
begin
  clk <= not clk after 5 ns when not fin;   -- 100 MHz

  -- ce_pix: un ciclo de cada cuatro (25 MHz)
  process (clk)
    variable n : natural := 0;
  begin
    if rising_edge(clk) then
      n := (n + 1) mod 4;
      if n = 0 then ce_pix <= '1'; else ce_pix <= '0'; end if;
    end if;
  end process;

  dut : entity work.vga_sync
    port map ( clk => clk, rst => rst, ce_pix => ce_pix, hsync => hsync,
               vsync => vsync, video_on => video_on, x => x, y => y );

  process
    variable pix_visibles, pix_hs_bajo, lineas_vs_bajo : natural := 0;
    variable pix_desde_hs, n_hs : natural := 0;
    variable hs_ant : std_logic := '1';
    variable max_x, max_y : natural := 0;
  begin
    wait for 100 ns;
    wait until rising_edge(clk);
    rst <= '0';
    -- Un cuadro completo = 800 * 525 pixeles. Se mira un pixel por cada ce_pix.
    for p in 0 to 800*525 - 1 loop
      wait until rising_edge(clk) and ce_pix = '1';
      wait until rising_edge(clk);           -- las salidas cambian un ciclo despues
      if video_on = '1' then pix_visibles := pix_visibles + 1; end if;
      if hsync = '0' then pix_hs_bajo := pix_hs_bajo + 1; end if;
      if vsync = '0' and x = 0 then lineas_vs_bajo := lineas_vs_bajo + 1; end if;
      if to_integer(x) > max_x then max_x := to_integer(x); end if;
      if to_integer(y) > max_y then max_y := to_integer(y); end if;
      -- Periodo de hsync: entre dos flancos de bajada hay 800 pixeles
      if hsync = '0' and hs_ant = '1' then
        if n_hs > 0 then
          assert pix_desde_hs = 800
            report "periodo de hsync = " & integer'image(pix_desde_hs) severity error;
        end if;
        n_hs := n_hs + 1;
        pix_desde_hs := 0;
      end if;
      pix_desde_hs := pix_desde_hs + 1;
      hs_ant := hsync;
      -- video_on solo dentro de 640x480
      if video_on = '1' then
        assert x < 640 and y < 480 report "video_on fuera de la zona visible" severity error;
      end if;
    end loop;

    assert pix_visibles = 640*480
      report "pixeles visibles = " & integer'image(pix_visibles) severity error;
    assert pix_hs_bajo = 96*525
      report "pixeles con hsync bajo = " & integer'image(pix_hs_bajo) severity error;
    assert lineas_vs_bajo = 2
      report "lineas con vsync bajo = " & integer'image(lineas_vs_bajo) severity error;
    assert max_x = 799 and max_y = 524
      report "x max = " & integer'image(max_x) & ", y max = " & integer'image(max_y) severity error;
    assert n_hs = 525 report "pulsos de hsync = " & integer'image(n_hs) severity error;

    report "tb_vga_sync OK: 307200 pixeles visibles, 525 lineas, hsync y vsync correctos";
    fin <= true;
    wait;
  end process;
end architecture;
