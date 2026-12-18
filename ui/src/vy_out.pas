{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Виведення кадру (в╕ха M0, #948): файл PBM P4 ╕ текст для терм╕нала.

  PBM P4 зб╕га╓ться з внутр╕шн╕м форматом кадру побайтово, тому еталон можна
  пор╕вняти будь-яким засобом (fc /b, cmp, sha256sum), без нашо╖ програми.
}
unit vy_out;

{$mode objfpc}{$H+}

interface

uses
  vy_os_types, vy_os, vy_frame;

{ Поверта╓ '' при усп╕ху, ╕накше текст помилки. ╤снуючий файл не перезапису╓ться. }
function WritePbm(const F: TFrame; const Path: string): string;
{ Малю╓ кадр у терм╕нал╕: кожен символ це два п╕ксел╕ по вертикал╕.
  Блоки Unicode (UTF-8) або, при Ascii, символи #, ', , ╕ проб╕л.
  LightTerminal: чорний п╕ксель показу╓ться символом (для св╕тлого фону),
  ╕накше св╕титься б╕лий п╕ксель (для темного фону, типово). }
procedure PrintFrame(const F: TFrame; Ascii, LightTerminal: Boolean);

implementation

function WritePbm(const F: TFrame; const Path: string): string;
var
  Header: string;
  Handle: File;
begin
  { Порожн╓ ╕м'я в FPC означа╓ стандартний вив╕д: без ц╕╓╖ перев╕рки
    BlockWrite писав би в консоль, а CloseFile ╖╖ закрива╓. }
  if Path = '' then
    Exit(#$D0#$CF#$D2#$CF#$D6#$CE#$A6#$CA' '#$DB#$CC#$D1#$C8'');
  if OsFileExists(Path) = osOk then
    Exit(#$C6#$C1#$CA#$CC' '#$D5#$D6#$C5' '#$A6#$D3#$CE#$D5#$A4', '#$CE#$C5' '#$D0#$C5#$D2#$C5#$DA#$C1#$D0#$C9#$D3#$D5#$C0': ' + Path);
  Header := 'P4' + #10 + OsIntToStr(F.Width) + ' ' + OsIntToStr(F.Height) + #10;
  AssignFile(Handle, Path);
  {$I-}
  Rewrite(Handle, 1);
  {$I+}
  if IOResult <> 0 then
    Exit(#$CE#$C5' '#$D7#$C4#$C1#$CC#$CF#$D3#$D1' '#$D3#$D4#$D7#$CF#$D2#$C9#$D4#$C9' '#$C6#$C1#$CA#$CC': ' + Path);
  BlockWrite(Handle, Header[1], Length(Header));
  if Length(F.Bits) > 0 then
    BlockWrite(Handle, F.Bits[0], Length(F.Bits));
  CloseFile(Handle);
  Result := '';
end;

procedure PrintFrame(const F: TFrame; Ascii, LightTerminal: Boolean);
const
  { UTF-8 байти нап╕вблок╕в: верхн╕й, нижн╕й, повний. }
  BlkTop = #$E2#$96#$80;
  BlkBottom = #$E2#$96#$84;
  BlkFull = #$E2#$96#$88;
var
  X, Y: LongInt;
  Top, Bottom: Boolean;
  Line: string;
begin
  Y := 0;
  while Y < F.Height do
  begin
    Line := '';
    for X := 0 to F.Width - 1 do
    begin
      Top := FrameGetPhys(F, X, Y);
      Bottom := FrameGetPhys(F, X, Y + 1);
      if not LightTerminal then
      begin
        Top := not Top;
        Bottom := not Bottom;
      end;
      if Ascii then
      begin
        if Top and Bottom then Line := Line + '#'
        else if Top then Line := Line + ''''
        else if Bottom then Line := Line + ','
        else Line := Line + ' ';
      end
      else
      begin
        if Top and Bottom then Line := Line + BlkFull
        else if Top then Line := Line + BlkTop
        else if Bottom then Line := Line + BlkBottom
        else Line := Line + ' ';
      end;
    end;
    WriteLn(Line);
    Inc(Y, 2);
  end;
end;

end.
