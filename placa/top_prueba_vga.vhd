-- =============================================================================
-- top_prueba_vga: prueba de la PARTE 1 sola en la placa, sin teclado ni FSM.
--
-- Pinta el rosco con datos de mentira controlados por los interruptores:
--   SW2..SW0  : fase (000 INICIO, 001 JUEGO, 010 ACIERTO, 011 FALLO, 100 FIN)
--   SW7..SW3  : letra actual (0 = A ... 24 = Z) -> su enunciado sale abajo
--   SW15      : '1' = los colores del rosco van cambiando cada segundo
-- El tiempo cuenta hacia atras de 150 a 0 en pantalla y en el display.
-- CPU_RESET reinicia todo.
--
-- Usa rom_preguntas y los paquetes de la parte 2 (anadelos al proyecto de Vivado).
-- =============================================================================
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.pasapalabra_pkg.all;

entity top_prueba_vga is
  port ( CLK100MHZ  : in  std_logic;
         CPU_RESETN : in  std_logic;
         SW         : in  std_logic_vector(15 downto 0);
         VGA_R, VGA_G, VGA_B : out std_logic_vector(3 downto 0);
         VGA_HS, VGA_VS      : out std_logic;
         AN         : out std_logic_vector(7 downto 0);
         SEG        : out std_logic_vector(6 downto 0);   -- CA..CG
         DP         : out std_logic );
end entity;

architecture estructural of top_prueba_vga is
  signal clk : std_logic;
  signal rst, rst_s1 : std_logic := '1';
  signal ce_pix, ce_1khz, ce_1hz : std_logic := '0';
  signal cnt_pix  : unsigned(1 downto 0) := (others => '0');
  signal cnt_1khz : unsigned(16 downto 0) := (others => '0');
  signal cnt_1hz  : unsigned(9 downto 0) := (others => '0');

  signal segundos : unsigned(7 downto 0) := to_unsigned(T_PARTIDA, 8);
  signal giro     : unsigned(1 downto 0) := (others => '0');
  signal letra    : unsigned(4 downto 0);
  signal rosco    : t_rosco;

  signal hsync, vsync, video_on : std_logic;
  signal x, y : unsigned(9 downto 0);
  signal txt_col  : unsigned(5 downto 0);
  signal txt_char : t_char;
  signal solucion : t_texto;
  signal audio_ini : unsigned(18 downto 0);
  signal audio_len : unsigned(15 downto 0);
begin
  clk <= CLK100MHZ;

  -- Reset: CPU_RESETN es activo a nivel bajo y asincrono -> se invierte y sincroniza
  process (clk)
  begin
    if rising_edge(clk) then
      rst_s1 <= not CPU_RESETN;
      rst    <= rst_s1;
    end if;
  end process;

  -- Clock enables: 25 MHz (pixel), 1 kHz (display) y 1 Hz (tiempo)
  process (clk)
  begin
    if rising_edge(clk) then
      ce_pix <= '0'; ce_1khz <= '0'; ce_1hz <= '0';
      cnt_pix <= cnt_pix + 1;
      if cnt_pix = 3 then ce_pix <= '1'; end if;
      if cnt_1khz = 99_999 then
        cnt_1khz <= (others => '0');
        ce_1khz  <= '1';
        if cnt_1hz = 999 then
          cnt_1hz <= (others => '0');
          ce_1hz  <= '1';
        else
          cnt_1hz <= cnt_1hz + 1;
        end if;
      else
        cnt_1khz <= cnt_1khz + 1;
      end if;
    end if;
  end process;

  -- Datos de mentira: tiempo que baja y rosco que gira
  process (clk)
  begin
    if rising_edge(clk) then
      if rst = '1' then
        segundos <= to_unsigned(T_PARTIDA, 8);
        giro <= (others => '0');
      elsif ce_1hz = '1' then
        if segundos = 0 then segundos <= to_unsigned(T_PARTIDA, 8);
        else segundos <= segundos - 1; end if;
        if SW(15) = '1' then giro <= giro + 1; end if;
      end if;
    end if;
  end process;

  letra <= unsigned(SW(7 downto 3)) when unsigned(SW(7 downto 3)) < N_LETRAS else (others => '0');

  process (giro)
  begin
    for i in 0 to N_LETRAS-1 loop
      rosco(i) <= std_logic_vector(to_unsigned(i mod 4, 2) + giro);
    end loop;
  end process;

  u_sync : entity work.vga_sync
    port map ( clk => clk, rst => rst, ce_pix => ce_pix, hsync => hsync,
               vsync => vsync, video_on => video_on, x => x, y => y );

  u_rom : entity work.rom_preguntas
    port map ( clk => clk, letra => letra, solucion => solucion,
               audio_ini => audio_ini, audio_len => audio_len,
               txt_col => txt_col, txt_char => txt_char );

  u_vga : entity work.renderizador_vga
    port map ( clk => clk, ce_pix => ce_pix, hsync_in => hsync, vsync_in => vsync,
               video_on => video_on, x => x, y => y, rosco => rosco,
               letra_actual => letra, fase => SW(2 downto 0),
               segundos => segundos, aciertos => to_unsigned(4, 5),
               fallos => to_unsigned(3, 5), respuesta => a_texto("PRUEBA"),
               solucion => solucion, txt_col => txt_col, txt_char => txt_char,
               vga_r => VGA_R, vga_g => VGA_G, vga_b => VGA_B,
               vga_hs => VGA_HS, vga_vs => VGA_VS );

  u_7seg : entity work.display_7seg
    port map ( clk => clk, rst => rst, ce_1khz => ce_1khz, segundos => segundos,
               aciertos => to_unsigned(4, 5), fallos => to_unsigned(3, 5),
               an => AN, seg => SEG );
  DP <= '1';   -- punto decimal apagado
end architecture;
