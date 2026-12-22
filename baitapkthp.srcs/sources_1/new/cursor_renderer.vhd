
library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;

entity cursor_renderer is
    Port (
        pixel_x       : in  STD_LOGIC_VECTOR(9 downto 0);
        pixel_y       : in  STD_LOGIC_VECTOR(9 downto 0);
        video_active  : in  STD_LOGIC;

        cursor_x      : in  STD_LOGIC_VECTOR(9 downto 0);
        cursor_y      : in  STD_LOGIC_VECTOR(9 downto 0);

        scroll_offset : in  STD_LOGIC_VECTOR(9 downto 0);

        red           : out STD_LOGIC_VECTOR(3 downto 0);
        green         : out STD_LOGIC_VECTOR(3 downto 0);
        blue          : out STD_LOGIC_VECTOR(3 downto 0)
    );
end cursor_renderer;

architecture Behavioral of cursor_renderer is

    type bitmap_type is array (0 to 15)
        of STD_LOGIC_VECTOR(15 downto 0);

    constant CURSOR_BITMAP : bitmap_type := (
        "1000000000000000",
        "1100000000000000",
        "1110000000000000",
        "1111000000000000",
        "1111100000000000",
        "1111110000000000",
        "1111111000000000",
        "1111111100000000",
        "1111111110000000",
        "1111111111000000",
        "1111111111100000",
        "1111111111110000",
        "0000001111000000",
        "0000000111100000",
        "0000000011000000",
        "0000000000000000"
    );

    -- Bo chuoi ASCII khong dau.
    -- Dau tieng Viet duoc ve rieng bang pixel.
    constant TEXT_LINE : string := "HOC VIEN KY THUAT MAT MA";

    constant TEXT_X : integer := 176;

    -- Font 5x7
    function font_row(
        ch  : character;
        row : integer
    ) return STD_LOGIC_VECTOR is
    begin

        case ch is

            when 'H' =>
                case row is
                    when 0 => return "10001";
                    when 1 => return "10001";
                    when 2 => return "10001";
                    when 3 => return "11111";
                    when 4 => return "10001";
                    when 5 => return "10001";
                    when 6 => return "10001";
                    when others => return "00000";
                end case;

            when 'O' =>
                case row is
                    when 0 => return "01110";
                    when 1 => return "10001";
                    when 2 => return "10001";
                    when 3 => return "10001";
                    when 4 => return "10001";
                    when 5 => return "10001";
                    when 6 => return "01110";
                    when others => return "00000";
                end case;

            when 'C' =>
                case row is
                    when 0 => return "01111";
                    when 1 => return "10000";
                    when 2 => return "10000";
                    when 3 => return "10000";
                    when 4 => return "10000";
                    when 5 => return "10000";
                    when 6 => return "01111";
                    when others => return "00000";
                end case;

            when 'V' =>
                case row is
                    when 0 => return "10001";
                    when 1 => return "10001";
                    when 2 => return "10001";
                    when 3 => return "10001";
                    when 4 => return "10001";
                    when 5 => return "01010";
                    when 6 => return "00100";
                    when others => return "00000";
                end case;

            when 'I' =>
                case row is
                    when 0 => return "11111";
                    when 1 => return "00100";
                    when 2 => return "00100";
                    when 3 => return "00100";
                    when 4 => return "00100";
                    when 5 => return "00100";
                    when 6 => return "11111";
                    when others => return "00000";
                end case;

            when 'E' =>
                case row is
                    when 0 => return "11111";
                    when 1 => return "10000";
                    when 2 => return "10000";
                    when 3 => return "11110";
                    when 4 => return "10000";
                    when 5 => return "10000";
                    when 6 => return "11111";
                    when others => return "00000";
                end case;

            when 'N' =>
                case row is
                    when 0 => return "10001";
                    when 1 => return "11001";
                    when 2 => return "11001";
                    when 3 => return "10101";
                    when 4 => return "10011";
                    when 5 => return "10011";
                    when 6 => return "10001";
                    when others => return "00000";
                end case;

            when 'K' =>
                case row is
                    when 0 => return "10001";
                    when 1 => return "10010";
                    when 2 => return "10100";
                    when 3 => return "11000";
                    when 4 => return "10100";
                    when 5 => return "10010";
                    when 6 => return "10001";
                    when others => return "00000";
                end case;

            when 'Y' =>
                case row is
                    when 0 => return "10001";
                    when 1 => return "10001";
                    when 2 => return "01010";
                    when 3 => return "00100";
                    when 4 => return "00100";
                    when 5 => return "00100";
                    when 6 => return "00100";
                    when others => return "00000";
                end case;

            when 'T' =>
                case row is
                    when 0 => return "11111";
                    when 1 => return "00100";
                    when 2 => return "00100";
                    when 3 => return "00100";
                    when 4 => return "00100";
                    when 5 => return "00100";
                    when 6 => return "00100";
                    when others => return "00000";
                end case;

            when 'U' =>
                case row is
                    when 0 => return "10001";
                    when 1 => return "10001";
                    when 2 => return "10001";
                    when 3 => return "10001";
                    when 4 => return "10001";
                    when 5 => return "10001";
                    when 6 => return "01110";
                    when others => return "00000";
                end case;

            when 'A' =>
                case row is
                    when 0 => return "01110";
                    when 1 => return "10001";
                    when 2 => return "10001";
                    when 3 => return "11111";
                    when 4 => return "10001";
                    when 5 => return "10001";
                    when 6 => return "10001";
                    when others => return "00000";
                end case;

            when 'M' =>
                case row is
                    when 0 => return "10001";
                    when 1 => return "11011";
                    when 2 => return "10101";
                    when 3 => return "10101";
                    when 4 => return "10001";
                    when 5 => return "10001";
                    when 6 => return "10001";
                    when others => return "00000";
                end case;

            when others =>
                return "00000";

        end case;

    end function;

begin

    process(
        pixel_x, pixel_y,
        cursor_x, cursor_y,
        scroll_offset, video_active
    )

        variable px          : integer;
        variable py          : integer;

        variable cx          : integer;
        variable cy          : integer;

        variable sx          : integer;
        variable sy          : integer;

        variable text_y      : integer;
        variable text_local_x : integer;
        variable text_local_y : integer;

        variable char_index  : integer;
        variable glyph_x     : integer;
        variable glyph_y     : integer;

        variable thumb_y     : integer;

        variable r           : STD_LOGIC_VECTOR(3 downto 0);
        variable g           : STD_LOGIC_VECTOR(3 downto 0);
        variable b           : STD_LOGIC_VECTOR(3 downto 0);

        variable text_pixel  : boolean;
        variable cursor_pixel : boolean;
        
        variable glyph_bits : STD_LOGIC_VECTOR(4 downto 0);

    begin

        px := to_integer(unsigned(pixel_x));
        py := to_integer(unsigned(pixel_y));

        cx := to_integer(unsigned(cursor_x));
        cy := to_integer(unsigned(cursor_y));

        sx := to_integer(unsigned(scroll_offset));

        -- Nen xanh
        r := "0000";
        g := "0000";
        b := "1111";

        text_pixel := false;
        cursor_pixel := false;

        -- Vi tri dong chu:
        -- scroll_offset = 260 -> y = 232
        -- 0 -> nam duoi man hinh
        -- 520 -> nam tren man hinh
        text_y := 492 - sx;

        ----------------------------------------------------
        -- VE DONG CHU
        ----------------------------------------------------
        text_local_x := px - TEXT_X;
        text_local_y := py - text_y;

        if text_local_x >= 0 and
           text_local_x < 24 * 12 and
           text_local_y >= 0 and
           text_local_y < 20 then

            char_index := text_local_x / 12;
            glyph_x := (text_local_x mod 12) / 2;

            -- Than chu: 5x7, moi pixel phong to 2x2
            if text_local_y >= 4 and
               text_local_y < 18 and
               glyph_x <= 4 then

                glyph_y := (text_local_y - 4) / 2;

                glyph_bits := font_row(
                    TEXT_LINE(char_index + 1),
                    glyph_y
                );

                if glyph_bits(4 - glyph_x) = '1' then
                    text_pixel := true;
                end if;

            end if;

            -- Dau mu cua E trong chu VIEN
            if char_index = 6 then

                if (text_local_y = 0 and glyph_x = 2) or
                   (text_local_y = 1 and (glyph_x = 1 or glyph_x = 3)) then

                    text_pixel := true;

                end if;

            end if;


            -- Dau mu cua A trong chu THUAT va MAT
            if char_index = 15 or char_index = 19 then

                if (text_local_y = 0 and glyph_x = 2) or
                   (text_local_y = 1 and (glyph_x = 1 or glyph_x = 3)) then

                    text_pixel := true;

                end if;

            end if;

            -- Dau nga tren A cuoi cung trong MA
                        if char_index = 10 or char_index = 23 then

                if (text_local_y = 0 and
                    (glyph_x = 1 or glyph_x = 3)) or
                   (text_local_y = 1 and
                    (glyph_x = 0 or glyph_x = 4)) then

                    text_pixel := true;

                end if;

            end if;

            -- Dau nang ben duoi O, E, A, A
            if char_index = 1 or
               char_index = 6 or
               char_index = 15 or
               char_index = 19 then

                if (text_local_y = 18 or
                    text_local_y = 19) and glyph_x = 2 then

                    text_pixel := true;

                end if;

            end if;

        
     end if;

        if text_pixel then
            r := "1111";
            g := "1111";
            b := "1111";
        end if;


        ----------------------------------------------------
        -- VE THANH SCROLLBAR BEN PHAI
        ----------------------------------------------------
        -- Track: x = 620..635, y = 20..459
        -- Thumb: cao 40 pixel
        thumb_y := 20 + (sx * 400) / 520;

        if px >= 620 and px <= 635 and
           py >= 20 and py <= 459 then

            -- Mau track xanh nhat
            r := "0011";
            g := "0111";
            b := "1111";

            -- Thumb mau trang
            if px >= 622 and px <= 633 and
               py >= thumb_y and
               py < thumb_y + 40 then

                r := "1111";
                g := "1111";
                b := "1111";

            end if;

        end if;


        ----------------------------------------------------
        -- VE CON TRO CHUOT 16x16
        ----------------------------------------------------
        if px >= cx and px < cx + 16 and
           py >= cy and py < cy + 16 then

            if CURSOR_BITMAP(py - cy)(15 - (px - cx)) = '1' then

                cursor_pixel := true;

            end if;

        end if;

        if cursor_pixel then
            r := "1111";
            g := "1111";
            b := "1111";
        end if;


        ----------------------------------------------------
        -- VIDEO BLANKING
        ----------------------------------------------------
        if video_active = '1' then

            red   <= r;
            green <= g;
            blue  <= b;

        else

            red   <= (others => '0');
            green <= (others => '0');
            blue  <= (others => '0');

        end if;

    end process;

end Behavioral;
