{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Виведення кадру (віха M0, #948): файл PBM P4 і текст для термінала.

  PBM P4 збігається з внутрішнім форматом кадру побайтово, тому еталон можна
  порівняти будь-яким засобом (fc /b, cmp, sha256sum), без нашої програми.
}
unit vy_out;

{$mode fpc}{$H+}{$CODEPAGE UTF8}

interface

uses
  vy_os_types, vy_os, vy_frame;

{ Повертає '' при успіху, інакше текст помилки. Існуючий файл не перезаписується. }
function WritePbm(const F: TFrame; const Path: string): string;
{ Малює кадр у терміналі: кожен символ це два пікселі по вертикалі.
  Блоки Unicode (UTF-8) або, при Ascii, символи #, ', , і пробіл.
  LightTerminal: чорний піксель показується символом (для світлого фону),
  інакше світиться білий піксель (для темного фону, типово). }
procedure PrintFrame(const F: TFrame; Ascii, LightTerminal: Boolean);

implementation

function WritePbm(const F: TFrame; const Path: string): string;
var
  Header: string;
  Handle: File;
begin
  { Порожнє ім'я в FPC означає стандартний вивід: без цієї перевірки
    BlockWrite писав би в консоль, а CloseFile її закриває. }
  if Path = '' then
    begin WritePbm := 'порожній шлях'; Exit; end;
  if OsFileExists(Path) = osOk then
    begin WritePbm := 'файл уже існує, не перезаписую: ' + Path; Exit; end;
  Header := 'P4' + #10 + OsIntToStr(F.Width) + ' ' + OsIntToStr(F.Height) + #10;
  Assign(Handle, Path);
  {$I-}
  Rewrite(Handle, 1);
  {$I+}
  if IOResult <> 0 then
    begin WritePbm := 'не вдалося створити файл: ' + Path; Exit; end;
  BlockWrite(Handle, Header[1], Length(Header));
  if Length(F.Bits) > 0 then
    BlockWrite(Handle, F.Bits[0], Length(F.Bits));
  Close(Handle);
  WritePbm := '';
end;

procedure PrintFrame(const F: TFrame; Ascii, LightTerminal: Boolean);
const
  { UTF-8 байти напівблоків: верхній, нижній, повний. }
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
