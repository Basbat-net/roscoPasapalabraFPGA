-- =============================================================================
-- tb_pantalla: "saca una foto" de la pantalla sin placa ni monitor.
--
-- Conecta vga_sync + renderizador_vga + rom_preguntas (de la parte 2) con un
-- estado de juego inventado, simula un cuadro completo y guarda lo que veria el
-- monitor en un fichero de imagen PPM (se abre con GIMP o se pasa a PNG).
--
-- Ademas comprueba:
--   * que vga_hs y vga_vs salen retrasados lo mismo que el color (6 ciclos)
--   * que fuera de la zona visible el color es negro
--   * algunos pixeles concretos (fondo, casilla acertada, casilla actual)
--
-- Genericos: FASE_G (0 INICIO, 1 JUEGO, 2 ACIERTO, 3 FALLO, 4 FIN, 5 TURNO,
--            6 REBOTE),
--            FICHERO, y para los modos de juego:
--            MODO_G (0 = 1 jugador, 1 = 1 contra 1, 3 = 1 contra 1 con rebote),
--            TURNO_G (0 = J1, 1 = J2) y GANADOR_G (0 empate, 1 J1, 2 J2: se
--            inventan unos marcadores que dan ese resultado y se pasan por el
--            arbitro de verdad).
-- Con MODO_G /= 0 tambien comprueba que el texto del jugador sale y con el
-- color correcto; con MODO_G = 0, que no aparece nada nuevo.
-- =============================================================================
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use std.textio.all;
use work.pasapalabra_pkg.all;

entity tb_pantalla is
  generic ( FASE_G    : natural := 1;
            FICHERO   : string  := "pantalla.ppm";
            MODO_G    : natural := 0;
            TURNO_G   : natural := 0;
            GANADOR_G : natural := 1 );
end entity;

architecture sim of tb_pantalla is
  signal clk    : std_logic := '0';
  signal rst    : std_logic := '1';
  signal ce_pix : std_logic := '0';
  signal fin    : boolean := false;

  signal hsync, vsync, video_on : std_logic;
  signal x, y : unsigned(9 downto 0);
  signal rosco : t_rosco;
  signal letra_actual : unsigned(4 downto 0) := to_unsigned(10, 5);   -- la L
  signal fase : t_fase;
  signal respuesta, solucion : t_texto;
  signal txt_col : unsigned(5 downto 0);
  signal txt_char : t_char;
  signal vga_r, vga_g, vga_b : std_logic_vector(3 downto 0);
  signal vga_hs, vga_vs : std_logic;
  signal sol_rom : t_texto;
  signal audio_ini : unsigned(18 downto 0);
  signal audio_len : unsigned(15 downto 0);
  signal modo : t_modo := std_logic_vector(to_unsigned(MODO_G, 2));
  signal turno : std_logic;
  signal a1, f1, a2, f2 : unsigned(4 downto 0);
  signal ganador : t_ganador;

  -- Retardo de referencia (tiene que coincidir con el del renderizador)
  constant RETARDO : natural := 6;
  type t_dly is array (1 to RETARDO) of unsigned(9 downto 0);
  signal xd, yd : t_dly;
  signal hs_d, vs_d, von_d : std_logic_vector(1 to RETARDO);
begin
  clk <= not clk after 5 ns when not fin;

  process (clk)
    variable n : natural := 0;
  begin
    if rising_edge(clk) then
      n := (n + 1) mod 4;
      if n = 0 then ce_pix <= '1'; else ce_pix <= '0'; end if;
    end if;
  end process;

  -- Estado del juego inventado: A..J con estados variados, el resto pendientes
  process (all)
  begin
    for i in 0 to N_LETRAS-1 loop
      if i < 10 then
        rosco(i) <= std_logic_vector(to_unsigned((i mod 3) + 1, 2));  -- acertada, fallada, pasada...
      else
        rosco(i) <= PENDIENTE;
      end if;
    end loop;
  end process;
  fase <= std_logic_vector(to_unsigned(FASE_G, 3));
  respuesta <= a_texto("LIBRETA");
  solucion  <= sol_rom;

  turno <= '1' when TURNO_G = 1 else '0';

  -- Marcadores inventados para cada resultado, pasados por el arbitro
  a1 <= to_unsigned(14, 5) when GANADOR_G = 1 else to_unsigned(9, 5) when GANADOR_G = 2 else to_unsigned(12, 5);
  f1 <= to_unsigned(3, 5)  when GANADOR_G = 1 else to_unsigned(6, 5) when GANADOR_G = 2 else to_unsigned(4, 5);
  a2 <= to_unsigned(9, 5)  when GANADOR_G = 1 else to_unsigned(14, 5) when GANADOR_G = 2 else to_unsigned(12, 5);
  f2 <= to_unsigned(6, 5)  when GANADOR_G = 1 else to_unsigned(3, 5) when GANADOR_G = 2 else to_unsigned(4, 5);
  u_arbitro : entity work.arbitro
    port map ( aciertos_j1 => a1, fallos_j1 => f1, aciertos_j2 => a2, fallos_j2 => f2,
               ganador => ganador );

  u_sync : entity work.vga_sync
    port map ( clk => clk, rst => rst, ce_pix => ce_pix, hsync => hsync,
               vsync => vsync, video_on => video_on, x => x, y => y );

  u_rom : entity work.rom_preguntas
    port map ( clk => clk, letra => letra_actual, solucion => sol_rom,
               audio_ini => audio_ini, audio_len => audio_len,
               txt_col => txt_col, txt_char => txt_char );

  dut : entity work.renderizador_vga
    port map ( clk => clk, ce_pix => ce_pix, hsync_in => hsync, vsync_in => vsync,
               video_on => video_on, x => x, y => y, rosco => rosco,
               letra_actual => letra_actual, fase => fase,
               segundos => to_unsigned(87, 8), aciertos => to_unsigned(4, 5),
               fallos => to_unsigned(3, 5), respuesta => respuesta, solucion => solucion,
               txt_col => txt_col, txt_char => txt_char,
               vga_r => vga_r, vga_g => vga_g, vga_b => vga_b,
               vga_hs => vga_hs, vga_vs => vga_vs,
               modo => modo, turno => turno,
               aciertos_j1 => a1, fallos_j1 => f1, aciertos_j2 => a2, fallos_j2 => f2,
               ganador => ganador );

  -- Copia retrasada de x, y y sincronismos para saber a que pixel pertenece el color
  process (clk)
  begin
    if rising_edge(clk) then
      xd <= x & xd(1 to RETARDO-1);
      yd <= y & yd(1 to RETARDO-1);
      hs_d <= hsync & hs_d(1 to RETARDO-1);
      vs_d <= vsync & vs_d(1 to RETARDO-1);
      von_d <= video_on & von_d(1 to RETARDO-1);
    end if;
  end process;

  process
    type t_img is array (0 to 639, 0 to 479) of natural range 0 to 4095;
    variable img : t_img;
    file f : text;
    variable l : line;
    variable c : natural;
    variable errores : natural := 0;
    -- cuantos pixeles de un color hay en un rectangulo
    impure function contar(x0, y0, x1, y1, col : natural) return natural is
      variable n : natural := 0;
    begin
      for px in x0 to x1 loop
        for py in y0 to y1 loop
          if img(px, py) = col then n := n + 1; end if;
        end loop;
      end loop;
      return n;
    end function;
    -- pixeles que no son fondo en un rectangulo
    impure function no_fondo(x0, y0, x1, y1 : natural) return natural is
    begin
      return (x1 - x0 + 1) * (y1 - y0 + 1) - contar(x0, y0, x1, y1, 16#113#);
    end function;
    constant AMARILLO : natural := 16#FD0#;
    constant CELESTE  : natural := 16#6AF#;
    constant VERDE    : natural := 16#2C3#;
    variable col_jug, col_sig : natural;
    function rgb(p : natural) return string is
    begin
      return integer'image(((p / 256) mod 16) * 17) & " " &
             integer'image(((p / 16) mod 16) * 17) & " " &
             integer'image((p mod 16) * 17);
    end function;
  begin
    wait for 100 ns;
    wait until rising_edge(clk);
    rst <= '0';
    -- Cuadro 0 (se descarta) y cuadro 1 (se guarda): 2 * 800*525*4 ciclos
    for k in 0 to 2*800*525*4 - 1 loop
      wait until rising_edge(clk);
      wait for 1 ns;
      -- Los sincronismos salen igual de retrasados que el color
      if k > 10 and (vga_hs /= hs_d(RETARDO) or vga_vs /= vs_d(RETARDO)) then
        errores := errores + 1;
      end if;
      c := to_integer(unsigned(vga_r)) * 256 + to_integer(unsigned(vga_g)) * 16 + to_integer(unsigned(vga_b));
      if von_d(RETARDO) = '0' and k > 10 then
        assert c = 0 report "color distinto de negro fuera de la zona visible" severity error;
      elsif k >= 800*525*4 then
        img(to_integer(xd(RETARDO)), to_integer(yd(RETARDO))) := c;
      end if;
    end loop;
    assert errores = 0 report "hsync/vsync desalineados con el color" severity error;

    -- Algunos pixeles concretos
    assert img(5, 470) = 16#113# report "el fondo no es azul oscuro" severity error;
    assert img(320 - 10, 60) = 16#2C3# report "la A (acertada) no es verde" severity error;
    assert img(420, 368 - 12) /= 16#113# report "no hay casilla en la L" severity error;
    if FASE_G = 1 or FASE_G = 6 then
      assert img(420 - 10, 368) = 16#F70# report "la letra actual (L) no es naranja" severity error;
    end if;

    -- Modos de juego. Fila de estado, columnas 33..41 = x 264..335, y 16..31
    if TURNO_G = 0 then col_jug := AMARILLO; col_sig := CELESTE;
    else                col_jug := CELESTE;  col_sig := AMARILLO; end if;
    if MODO_G = 0 then
      assert no_fondo(264, 16, 335, 31) = 0
        report "modo 1 jugador: no deberia salir JUGADOR en la fila de estado" severity error;
      if FASE_G = 0 then
        assert contar(256, 272, 383, 287, CELESTE) > 0
          report "INICIO: falta el modo (1 JUGADOR)" severity error;
      end if;
    else
      if FASE_G >= 1 and FASE_G <= 3 then
        assert contar(264, 16, 335, 31, col_jug) > 50
          report "1 contra 1: falta JUGADOR n con su color en la fila de estado" severity error;
      end if;
      if FASE_G = 1 then
        assert contar(256, 160, 383, 175, col_jug) > 50
          report "1 contra 1: falta JUGADOR n en el centro (fila 10)" severity error;
      end if;
      if FASE_G = 6 then
        assert contar(256, 160, 383, 175, AMARILLO) > 50 and contar(256, 176, 383, 191, col_jug) > 50
          report "REBOTE: faltan REBOTE! y el jugador que rebota (filas 10 y 11)" severity error;
      end if;
      if FASE_G = 5 then
        assert contar(256, 208, 383, 223, col_sig) > 50
          report "TURNO: falta el jugador que entra, con su color (fila 13)" severity error;
      end if;
      if FASE_G = 4 then
        assert contar(256, 208, 383, 223, AMARILLO) > 50 and contar(256, 240, 383, 255, CELESTE) > 50
          report "FIN 1 contra 1: faltan los marcadores de J1 y J2" severity error;
        assert contar(256, 288, 383, 303, VERDE) > 50
          report "FIN 1 contra 1: falta el ganador (fila 18)" severity error;
      end if;
    end if;

    -- Imagen PPM de texto (P3)
    file_open(f, FICHERO, write_mode);
    write(l, string'("P3")); writeline(f, l);
    write(l, string'("640 480 255")); writeline(f, l);
    for py in 0 to 479 loop
      for px in 0 to 639 loop
        write(l, rgb(img(px, py)));
        writeline(f, l);
      end loop;
    end loop;
    file_close(f);

    report "tb_pantalla OK (fase " & integer'image(FASE_G) & "): imagen en " & FICHERO;
    fin <= true;
    wait;
  end process;
end architecture;
