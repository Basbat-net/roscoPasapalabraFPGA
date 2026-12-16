-- =============================================================================
-- renderizador_vga: decide el color de cada pixel, sin framebuffer.
--
-- Para cada (x, y) que llega de vga_sync calcula si el pixel cae en:
--   1) una de las 25 casillas del rosco (circulo de 32x32 con su letra), o
--   2) un caracter de texto (rejilla de 80 x 30 caracteres de 8x16 pixeles), o
--   3) el fondo.
--
-- Funciona como una cadena de montaje (pipeline) de 6 etapas que avanza en cada
-- ciclo de clk (100 MHz). Como el pixel dura 4 ciclos y todas las senales se
-- retrasan lo mismo (incluidos hsync y vsync), la imagen sale bien alineada,
-- solo que 6 ciclos (1,5 pixeles) mas tarde, cosa que el monitor no nota.
--
--   E0  x,y -> caja de cada circulo (25 comparaciones) y peticion txt_col a la ROM
--   E1  codificador de prioridad del circulo; caracter de texto y su color
--   E2  direccion de la fuente (texto); dx,dy dentro del circulo
--   E3  bit del glifo de texto; mascara del circulo; direccion de la letra del circulo
--   E4  bit del glifo de la letra del circulo (puerto B de la fuente)
--   E5  mezcla final -> registros de salida
--
-- Pantalla (filas de texto de 16 px, columnas de 8 px):
--   fila 1      : TIEMPO, ACIERTOS y FALLOS
--   anillo      : 25 circulos de radio 16 en un anillo de radio 170 con centro (320,230)
--   filas 12-17 : mensajes de la fase dentro del anillo (columnas 32..47)
--   fila 27     : enunciado de la pregunta (64 caracteres, columnas 8..71)
--
-- Modos de juego (entradas modo, turno, marcadores de J1/J2 y ganador):
--   INICIO      : fila 17 = modo elegido con los switches
--   1 contra 1  : "JUGADOR n" en la fila 1 (columnas 33..41) y en la fila 10,
--                 en amarillo (J1) o celeste (J2). Rosco, tiempo y marcador
--                 son los del jugador del turno (los multiplexa el nucleo).
--   F_TURNO     : "TURNO DEL / JUGADOR n / PULSA EL BOTON CENTRAL"
--   FIN 1 vs 1  : aciertos y fallos de los dos y "GANA JUGADOR n" o "EMPATE"
--   F_REBOTE    : "REBOTE! / JUGADOR n / RESPUESTA:" con el enunciado; se ve el
--                 rosco del que rebota con la letra en juego en naranja
--   En modo 1 jugador todo se ve exactamente igual que antes.
-- =============================================================================
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.pasapalabra_pkg.all;

entity renderizador_vga is
  port ( clk          : in  std_logic;
         ce_pix       : in  std_logic;   -- no hace falta dentro (el pipeline va a 100 MHz); se deja por la interfaz
         hsync_in     : in  std_logic;
         vsync_in     : in  std_logic;
         video_on     : in  std_logic;
         x, y         : in  unsigned(9 downto 0);
         rosco        : in  t_rosco;
         letra_actual : in  unsigned(4 downto 0);
         fase         : in  t_fase;
         segundos     : in  unsigned(7 downto 0);
         aciertos     : in  unsigned(4 downto 0);
         fallos       : in  unsigned(4 downto 0);
         respuesta    : in  t_texto;
         solucion     : in  t_texto;   -- se muestra en FALLO
         txt_col      : out unsigned(5 downto 0);
         txt_char     : in  t_char;    -- llega 1 ciclo despues de pedir txt_col
         vga_r, vga_g, vga_b : out std_logic_vector(3 downto 0);
         vga_hs, vga_vs      : out std_logic;
         -- Modos de juego (al final y con valor por defecto: el modo 1
         -- jugador y sus testbenches no los necesitan)
         modo         : in  t_modo    := "00";
         turno        : in  std_logic := '0';
         aciertos_j1, fallos_j1 : in unsigned(4 downto 0) := (others => '0');
         aciertos_j2, fallos_j2 : in unsigned(4 downto 0) := (others => '0');
         ganador      : in  t_ganador := EMPATE );
end entity;

architecture rtl of renderizador_vga is

  ---------------------------------------------------------------------------
  -- Colores (RGB de 4 bits cada uno)
  ---------------------------------------------------------------------------
  subtype t_rgb is std_logic_vector(11 downto 0);
  constant C_FONDO    : t_rgb := x"113";
  constant C_BLANCO   : t_rgb := x"FFF";
  constant C_GRIS     : t_rgb := x"999";
  constant C_AMARILLO : t_rgb := x"FD0";
  constant C_VERDE    : t_rgb := x"2C3";
  constant C_ROJO     : t_rgb := x"E22";
  constant C_AZUL     : t_rgb := x"25D";
  constant C_CELESTE  : t_rgb := x"6AF";
  constant C_NARANJA  : t_rgb := x"F70";

  -- Color del texto: codigo de 3 bits -> paleta
  subtype t_col is unsigned(2 downto 0);
  constant T_BLANCO   : t_col := "000";
  constant T_GRIS     : t_col := "001";
  constant T_AMARILLO : t_col := "010";
  constant T_VERDE    : t_col := "011";
  constant T_ROJO     : t_col := "100";
  constant T_CELESTE  : t_col := "101";
  function paleta(c : t_col) return t_rgb is
  begin
    case c is
      when T_GRIS     => return C_GRIS;
      when T_AMARILLO => return C_AMARILLO;
      when T_VERDE    => return C_VERDE;
      when T_ROJO     => return C_ROJO;
      when T_CELESTE  => return C_CELESTE;
      when others     => return C_BLANCO;
    end case;
  end function;

  ---------------------------------------------------------------------------
  -- Geometria del rosco: centros de las 25 casillas (A arriba, sentido horario)
  ---------------------------------------------------------------------------
  type t_coord is array (0 to N_LETRAS-1) of natural;
  constant CX : t_coord := (320, 362, 402, 436, 464, 482, 490, 487, 474, 451, 420, 383, 341,
                            299, 257, 220, 189, 166, 153, 150, 158, 176, 204, 238, 278);
  constant CY : t_coord := ( 60,  65,  81, 106, 139, 177, 219, 262, 302, 338, 368, 388, 399,
                            399, 388, 368, 338, 302, 262, 219, 177, 139, 106,  81,  65);
  constant RADIO : natural := 16;   -- media caja de 32x32

  -- rom_circulo: mascaras de 32x32 calculadas al elaborar (no ocupan BRAM).
  -- Se trabaja en medios pixeles para que el centro sea (15,5 ; 15,5).
  type t_mascara is array (0 to 31) of std_logic_vector(0 to 31);
  function crear_mascara(r2 : natural) return t_mascara is
    variable m : t_mascara := (others => (others => '0'));
    variable d2 : integer;
  begin
    for fy in 0 to 31 loop
      for fx in 0 to 31 loop
        d2 := (2*fx-31)**2 + (2*fy-31)**2;
        if d2 <= r2 then
          m(fy)(fx) := '1';
        end if;
      end loop;
    end loop;
    return m;
  end function;
  constant M_CIRCULO : t_mascara := crear_mascara(31**2);  -- radio 15,5 px
  constant M_INTERIOR: t_mascara := crear_mascara(25**2);  -- radio 12,5 px (lo de fuera es el borde)

  ---------------------------------------------------------------------------
  -- Textos fijos (16 caracteres) y fila de estado (80 caracteres)
  ---------------------------------------------------------------------------
  type t_linea16 is array (0 to 15) of t_char;
  type t_linea80 is array (0 to 79) of t_char;
  function L16(s : string) return t_linea16 is
    variable r : t_linea16 := (others => x"20");
  begin
    for i in 0 to s'length-1 loop
      r(i) := a_char(s(s'low + i));
    end loop;
    return r;
  end function;
  function L80(s : string) return t_linea80 is
    variable r : t_linea80 := (others => x"20");
  begin
    for i in 0 to s'length-1 loop
      r(i) := a_char(s(s'low + i));
    end loop;
    return r;
  end function;

  --                                 "0123456789ABCDEF"
  constant TX_TITULO    : t_linea16 := L16("  PASAPALABRA   ");
  constant TX_PULSA     : t_linea16 := L16(" PULSA EL BOTON ");
  constant TX_CENTRAL   : t_linea16 := L16(" CENTRAL (BTNC) ");
  constant TX_RESPUESTA : t_linea16 := L16("   RESPUESTA:   ");
  constant TX_CORRECTO  : t_linea16 := L16("   CORRECTO!    ");
  constant TX_ERROR     : t_linea16 := L16("  INCORRECTO!   ");
  constant TX_SOLUCION  : t_linea16 := L16(" LA SOLUCION ES ");
  constant TX_FIN       : t_linea16 := L16("  FIN  PARTIDA  ");
  constant TX_ACIERTOS  : t_linea16 := L16("  ACIERTOS: ##  ");
  constant TX_FALLOS    : t_linea16 := L16("  FALLOS:   ##  ");
  constant TX_OTRA      : t_linea16 := L16(" BTNC: JUGAR YA ");
  -- Modos de juego
  constant TX_MODO1     : t_linea16 := L16("   1 JUGADOR    ");
  constant TX_MODO2     : t_linea16 := L16("   1 CONTRA 1   ");
  constant TX_MODO3     : t_linea16 := L16("1VS1 CON REBOTE ");
  constant TX_JUGADOR   : t_linea16 := L16("   JUGADOR #    ");
  constant TX_TURNO_DEL : t_linea16 := L16("   TURNO DEL    ");
  constant TX_J1_ACI    : t_linea16 := L16("J1 ACIERTOS: ## ");
  constant TX_J1_FAL    : t_linea16 := L16("J1 FALLOS:   ## ");
  constant TX_J2_ACI    : t_linea16 := L16("J2 ACIERTOS: ## ");
  constant TX_J2_FAL    : t_linea16 := L16("J2 FALLOS:   ## ");
  constant TX_GANA      : t_linea16 := L16(" GANA JUGADOR # ");
  constant TX_EMPATE    : t_linea16 := L16("     EMPATE     ");
  constant TX_REBOTE    : t_linea16 := L16("    REBOTE!     ");
  constant COL_JUG_ESTADO : natural := 33;   -- "JUGADOR n" en la fila de estado
  -- Fila de estado: '#' marca donde van las cifras
  constant TX_ESTADO : t_linea80 := L80(
    "  TIEMPO: ###                                      ACIERTOS: ##    FALLOS: ##");

  constant COL_MSG   : natural := 32;   -- primera columna de los mensajes centrales
  constant COL_ENUN  : natural := 8;    -- primera columna del enunciado
  constant FILA_ENUN : natural := 27;

  -- Binario (8 bits) a 3 cifras BCD por el metodo "suma 3 y desplaza"
  function a_bcd(v : unsigned(7 downto 0)) return unsigned is
    variable b : unsigned(11 downto 0) := (others => '0');
  begin
    for i in 7 downto 0 loop
      if b(3 downto 0)  > 4 then b(3 downto 0)  := b(3 downto 0)  + 3; end if;
      if b(7 downto 4)  > 4 then b(7 downto 4)  := b(7 downto 4)  + 3; end if;
      if b(11 downto 8) > 4 then b(11 downto 8) := b(11 downto 8) + 3; end if;
      b := b(10 downto 0) & v(i);
    end loop;
    return b;
  end function;
  function cifra(d : unsigned(3 downto 0)) return t_char is
  begin
    return std_logic_vector(x"3" & d);   -- '0' = x"30"
  end function;
  -- Caracter i (0..15) de un t_texto
  function car(t : t_texto; i : natural) return t_char is
  begin
    return t(t'high - 8*i downto t'high - 8*i - 7);
  end function;

  ---------------------------------------------------------------------------
  -- Senales del pipeline (el sufijo es la etapa)
  ---------------------------------------------------------------------------
  signal bcd_seg, bcd_aci, bcd_fal : unsigned(11 downto 0);
  signal es_juego : std_logic;
  signal bcd_a1, bcd_f1, bcd_a2, bcd_f2 : unsigned(11 downto 0);
  signal dos_j    : std_logic;                 -- modo 1 contra 1 (con o sin rebote)

  constant RETARDO : natural := 6;
  signal hs_d, vs_d, von_d : std_logic_vector(1 to RETARDO);

  -- E1
  signal x1, y1     : unsigned(9 downto 0);
  signal caja1      : std_logic_vector(0 to N_LETRAS-1);
  -- E2
  signal x2, y2     : unsigned(9 downto 0);
  signal circ2      : std_logic;
  signal idx2       : natural range 0 to N_LETRAS-1;
  signal cod2       : t_char;
  signal tcol2      : t_col;
  -- E3
  signal fx3        : unsigned(2 downto 0);
  signal tcol3      : t_col;
  signal circ3      : std_logic;
  signal idx3       : natural range 0 to N_LETRAS-1;
  signal dx3, dy3   : unsigned(4 downto 0);
  -- E4
  signal txt4       : std_logic;
  signal tcol4      : t_col;
  signal circ4, dentro4, interior4, zona4 : std_logic;
  signal relleno4, borde4 : t_rgb;
  signal gx4        : unsigned(2 downto 0);
  -- E5
  signal txt5       : std_logic;
  signal tcol5      : t_col;
  signal circ5, dentro5, interior5, letra5 : std_logic;
  signal relleno5, borde5 : t_rgb;

  signal fuente_dir_a, fuente_dir_b : unsigned(11 downto 0);
  signal fuente_a, fuente_b         : std_logic_vector(7 downto 0);

begin

  -- Cifras de los marcadores (cambian como mucho una vez por segundo)
  process (clk)
  begin
    if rising_edge(clk) then
      bcd_seg <= a_bcd(segundos);
      bcd_aci <= a_bcd(resize(aciertos, 8));
      bcd_fal <= a_bcd(resize(fallos, 8));
      if fase = F_JUEGO or fase = F_REBOTE then es_juego <= '1'; else es_juego <= '0'; end if;
      bcd_a1 <= a_bcd(resize(aciertos_j1, 8));
      bcd_f1 <= a_bcd(resize(fallos_j1, 8));
      bcd_a2 <= a_bcd(resize(aciertos_j2, 8));
      bcd_f2 <= a_bcd(resize(fallos_j2, 8));
      dos_j  <= modo(0);
    end if;
  end process;

  -- Peticion del caracter del enunciado a rom_preguntas (respuesta en E1)
  process (x)
    variable col : integer;
  begin
    col := to_integer(x(9 downto 3)) - COL_ENUN;
    if col >= 0 and col < LONG_ENUN then
      txt_col <= to_unsigned(col, 6);
    else
      txt_col <= (others => '0');
    end if;
  end process;

  -- Fuente 8x16: puerto A para el texto, puerto B para las letras del rosco
  u_fuente : entity work.rom_fuente
    port map ( clk => clk, dir_a => fuente_dir_a, dato_a => fuente_a,
               dir_b => fuente_dir_b, dato_b => fuente_b );

  pipeline : process (clk)
    variable fila, col : natural;
    variable c         : t_char;
    variable tc        : t_col;
    variable hay       : std_logic;
    variable k         : natural range 0 to N_LETRAS-1;
    variable dx, dy    : integer;
    variable color     : t_rgb;
    variable jug_tc    : t_col;    -- color del jugador del turno
    variable jug_c     : t_char;   -- '1' o '2'
    variable sig_tc    : t_col;    -- color del jugador que entra (F_TURNO)
    variable sig_c     : t_char;
  begin
    if rising_edge(clk) then
      -- Sincronismos: se retrasan lo mismo que el color
      hs_d  <= hsync_in & hs_d(1 to RETARDO-1);
      vs_d  <= vsync_in & vs_d(1 to RETARDO-1);
      von_d <= video_on & von_d(1 to RETARDO-1);

      ----------------------------------------------------------------- E0
      x1 <= x;
      y1 <= y;
      for i in 0 to N_LETRAS-1 loop
        if x >= CX(i)-RADIO and x < CX(i)+RADIO and y >= CY(i)-RADIO and y < CY(i)+RADIO then
          caja1(i) <= '1';
        else
          caja1(i) <= '0';
        end if;
      end loop;

      ----------------------------------------------------------------- E1
      x2 <= x1;
      y2 <= y1;
      -- Circulo: el primero que contenga al pixel (las cajas no se solapan)
      hay := '0'; k := 0;
      for i in N_LETRAS-1 downto 0 loop
        if caja1(i) = '1' then
          hay := '1'; k := i;
        end if;
      end loop;
      circ2 <= hay;
      idx2  <= k;
      -- Texto: que caracter toca en (fila, col) y de que color
      fila := to_integer(y1(9 downto 4));
      col  := to_integer(x1(9 downto 3));
      c  := x"20";
      tc := T_BLANCO;
      if turno = '0' then
        jug_tc := T_AMARILLO; jug_c := x"31"; sig_tc := T_CELESTE;  sig_c := x"32";
      else
        jug_tc := T_CELESTE;  jug_c := x"32"; sig_tc := T_AMARILLO; sig_c := x"31";
      end if;
      if fila = 1 and dos_j = '1' and fase /= F_INICIO and fase /= F_FIN and
         col >= COL_JUG_ESTADO and col < COL_JUG_ESTADO + 9 then
        -- 1 contra 1: "JUGADOR n" entre el tiempo y los aciertos
        c := TX_JUGADOR(col - COL_JUG_ESTADO + 3);
        if col = COL_JUG_ESTADO + 8 then c := jug_c; end if;
        tc := jug_tc;
      elsif fila = 1 and col < 80 then
        c := TX_ESTADO(col);
        case col is
          when 10 => c := cifra(bcd_seg(11 downto 8));
          when 11 => c := cifra(bcd_seg(7 downto 4));
          when 12 => c := cifra(bcd_seg(3 downto 0));
          when 61 => c := cifra(bcd_aci(7 downto 4));
          when 62 => c := cifra(bcd_aci(3 downto 0));
          when 75 => c := cifra(bcd_fal(7 downto 4));
          when 76 => c := cifra(bcd_fal(3 downto 0));
          when others => null;
        end case;
        if col < 40 then tc := T_AMARILLO; elsif col < 66 then tc := T_VERDE; else tc := T_ROJO; end if;
      elsif col >= COL_MSG and col < COL_MSG + 16 then
        -- Mensajes del centro del rosco, segun la fase
        case fase is
          when F_INICIO =>
            if    fila = 12 then c := TX_TITULO(col - COL_MSG);  tc := T_AMARILLO;
            elsif fila = 14 then c := TX_PULSA(col - COL_MSG);
            elsif fila = 15 then c := TX_CENTRAL(col - COL_MSG);
            elsif fila = 17 then tc := T_CELESTE;      -- modo elegido con SW1 SW0
              if    modo = "11" then c := TX_MODO3(col - COL_MSG);
              elsif modo = "01" then c := TX_MODO2(col - COL_MSG);
              else                   c := TX_MODO1(col - COL_MSG);
              end if;
            end if;
          when F_TURNO =>
            if    fila = 12 then c := TX_TURNO_DEL(col - COL_MSG); tc := T_GRIS;
            elsif fila = 13 then c := TX_JUGADOR(col - COL_MSG);   tc := sig_tc;
              if col = COL_MSG + 11 then c := sig_c; end if;
            elsif fila = 15 then c := TX_PULSA(col - COL_MSG);
            elsif fila = 16 then c := TX_CENTRAL(col - COL_MSG);
            end if;
          when F_REBOTE =>
            if    fila = 10 then c := TX_REBOTE(col - COL_MSG);    tc := T_AMARILLO;
            elsif fila = 11 then c := TX_JUGADOR(col - COL_MSG);   tc := jug_tc;
              if col = COL_MSG + 11 then c := jug_c; end if;
            elsif fila = 13 then c := TX_RESPUESTA(col - COL_MSG); tc := T_GRIS;
            elsif fila = 15 then c := car(respuesta, col - COL_MSG); tc := T_AMARILLO;
            end if;
          when F_JUEGO =>
            if    fila = 10 and dos_j = '1' then c := TX_JUGADOR(col - COL_MSG); tc := jug_tc;
              if col = COL_MSG + 11 then c := jug_c; end if;
            elsif fila = 12 then c := TX_RESPUESTA(col - COL_MSG); tc := T_GRIS;
            elsif fila = 14 then c := car(respuesta, col - COL_MSG); tc := T_AMARILLO;
            end if;
          when F_ACIERTO =>
            if    fila = 12 then c := TX_CORRECTO(col - COL_MSG);  tc := T_VERDE;
            elsif fila = 14 then c := car(respuesta, col - COL_MSG); tc := T_VERDE;
            end if;
          when F_FALLO =>
            if    fila = 12 then c := TX_ERROR(col - COL_MSG);     tc := T_ROJO;
            elsif fila = 14 then c := TX_SOLUCION(col - COL_MSG);
            elsif fila = 15 then c := car(solucion, col - COL_MSG); tc := T_AMARILLO;
            end if;
          when F_FIN =>
            if dos_j = '1' then
              -- 1 contra 1: marcador de los dos y ganador
              if    fila = 11 then c := TX_FIN(col - COL_MSG);     tc := T_AMARILLO;
              elsif fila = 13 then c := TX_J1_ACI(col - COL_MSG);  tc := T_AMARILLO;
                if col = COL_MSG + 13 then c := cifra(bcd_a1(7 downto 4)); end if;
                if col = COL_MSG + 14 then c := cifra(bcd_a1(3 downto 0)); end if;
              elsif fila = 14 then c := TX_J1_FAL(col - COL_MSG);  tc := T_AMARILLO;
                if col = COL_MSG + 13 then c := cifra(bcd_f1(7 downto 4)); end if;
                if col = COL_MSG + 14 then c := cifra(bcd_f1(3 downto 0)); end if;
              elsif fila = 15 then c := TX_J2_ACI(col - COL_MSG);  tc := T_CELESTE;
                if col = COL_MSG + 13 then c := cifra(bcd_a2(7 downto 4)); end if;
                if col = COL_MSG + 14 then c := cifra(bcd_a2(3 downto 0)); end if;
              elsif fila = 16 then c := TX_J2_FAL(col - COL_MSG);  tc := T_CELESTE;
                if col = COL_MSG + 13 then c := cifra(bcd_f2(7 downto 4)); end if;
                if col = COL_MSG + 14 then c := cifra(bcd_f2(3 downto 0)); end if;
              elsif fila = 18 then tc := T_VERDE;
                if    ganador = GANA_J1 then c := TX_GANA(col - COL_MSG);
                  if col = COL_MSG + 14 then c := x"31"; end if;
                elsif ganador = GANA_J2 then c := TX_GANA(col - COL_MSG);
                  if col = COL_MSG + 14 then c := x"32"; end if;
                else                         c := TX_EMPATE(col - COL_MSG);
                end if;
              elsif fila = 19 then c := TX_OTRA(col - COL_MSG);    tc := T_GRIS;
              end if;
            elsif fila = 12 then c := TX_FIN(col - COL_MSG);       tc := T_AMARILLO;
            elsif fila = 14 then c := TX_ACIERTOS(col - COL_MSG);  tc := T_VERDE;
              if col = COL_MSG + 12 then c := cifra(bcd_aci(7 downto 4)); end if;
              if col = COL_MSG + 13 then c := cifra(bcd_aci(3 downto 0)); end if;
            elsif fila = 15 then c := TX_FALLOS(col - COL_MSG);    tc := T_ROJO;
              if col = COL_MSG + 12 then c := cifra(bcd_fal(7 downto 4)); end if;
              if col = COL_MSG + 13 then c := cifra(bcd_fal(3 downto 0)); end if;
            elsif fila = 17 then c := TX_OTRA(col - COL_MSG);      tc := T_GRIS;
            end if;
          when others => null;
        end case;
      end if;
      -- Enunciado (llega de rom_preguntas, pedido en E0)
      if fila = FILA_ENUN and col >= COL_ENUN and col < COL_ENUN + LONG_ENUN and
         (fase = F_JUEGO or fase = F_ACIERTO or fase = F_FALLO or fase = F_REBOTE) then
        c  := txt_char;
        tc := T_BLANCO;
      end if;
      cod2  <= c;
      tcol2 <= tc;

      ----------------------------------------------------------------- E2
      fx3   <= x2(2 downto 0);
      tcol3 <= tcol2;
      circ3 <= circ2;
      idx3  <= idx2;
      dx := to_integer(x2) - (CX(idx2) - RADIO);
      dy := to_integer(y2) - (CY(idx2) - RADIO);
      dx3 <= to_unsigned(dx mod 32, 5);
      dy3 <= to_unsigned(dy mod 32, 5);
      -- (fuente_dir_a = cod2 & fila del glifo, ver abajo)

      ----------------------------------------------------------------- E3
      -- fuente_a ya tiene la fila del glifo de texto
      txt4  <= fuente_a(7 - to_integer(fx3));
      tcol4 <= tcol3;
      circ4 <= circ3;
      dentro4   <= M_CIRCULO(to_integer(dy3))(to_integer(dx3));
      interior4 <= M_INTERIOR(to_integer(dy3))(to_integer(dx3));
      if dx3 >= 12 and dx3 < 20 and dy3 >= 8 and dy3 < 24 then
        zona4 <= '1';
      else
        zona4 <= '0';
      end if;
      gx4 <= resize(dx3 - 12, 3);
      -- Color de la casilla segun su estado
      case rosco(idx3) is
        when ACERTADA => color := C_VERDE;
        when FALLADA  => color := C_ROJO;
        when PASADA   => color := C_CELESTE;
        when others   => color := C_AZUL;
      end case;
      if es_juego = '1' and idx3 = to_integer(letra_actual) then
        relleno4 <= C_NARANJA;
        borde4   <= C_BLANCO;
      else
        relleno4 <= color;
        borde4   <= color;
      end if;

      ----------------------------------------------------------------- E4
      -- fuente_b ya tiene la fila del glifo de la letra del circulo
      txt5 <= txt4;  tcol5 <= tcol4;
      circ5 <= circ4; dentro5 <= dentro4; interior5 <= interior4;
      relleno5 <= relleno4; borde5 <= borde4;
      letra5 <= zona4 and fuente_b(7 - to_integer(gx4));

      ----------------------------------------------------------------- E5
      if von_d(5) = '0' then
        color := x"000";                         -- fuera de la zona visible: negro
      elsif circ5 = '1' and dentro5 = '1' then
        if letra5 = '1' then
          color := C_BLANCO;                     -- la letra
        elsif interior5 = '1' then
          color := relleno5;
        else
          color := borde5;
        end if;
      elsif txt5 = '1' then
        color := paleta(tcol5);
      else
        color := C_FONDO;
      end if;
      vga_r <= color(11 downto 8);
      vga_g <= color(7 downto 4);
      vga_b <= color(3 downto 0);
    end if;
  end process;

  vga_hs <= hs_d(RETARDO);
  vga_vs <= vs_d(RETARDO);

  -- Direcciones de la fuente (las registra la propia ROM)
  fuente_dir_a <= unsigned(cod2) & y2(3 downto 0);                                   -- en E2
  fuente_dir_b <= unsigned(LETRA_ASCII(idx3)) & resize(dy3 - 8, 4);                   -- en E3

end architecture;
