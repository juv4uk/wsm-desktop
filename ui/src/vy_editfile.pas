{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Читання й запис файла для буфера редактора (#1472). Запис атомарний: спершу сусідній
  тимчасовий файл із fsync, потім перейменування. Окремо від vy_editbuf, щоб буфер не
  залежав від файлової системи.
}
unit vy_editfile;

{$mode fpc}{$H+}{$CODEPAGE UTF8}

interface

uses
  vy_editbuf;

const
  EditFileMax = 16 * 1024 * 1024;

{ '' або причина; при помилці буфер не змінюється. }
function EditLoadFile(const Path: string; var B: TEditBuf): string;
{ '' або причина; при помилці старий файл лишається цілим. }
function EditSaveFile(const Path: string; var B: TEditBuf): string;

implementation

uses
  SysUtils, Classes{$IFDEF UNIX}, BaseUnix{$ENDIF};

function EditLoadFile(const Path: string; var B: TEditBuf): string;
var
  H: THandle;
  Text: string;
  N, Size: Int64;
  {$IFDEF UNIX}
  St: Stat;
  {$ENDIF}
begin
  EditLoadFile := '';
  {$IFDEF UNIX}
  { канал чи пристрій замість файла підвісив би систему }
  if (FpStat(Path, St) <> 0) or not FpS_ISREG(St.st_mode) then
    begin EditLoadFile := AnsiString('не звичайний файл: ') + Path; Exit; end;
  {$ENDIF}
  Text := '';
  { Без винятків: FileOpen/FileRead повертають код, тож FPC mode обходиться
    без try..finally і try..except. }
  H := FileOpen(Path, fmOpenRead or fmShareDenyNone);
  if H = THandle(-1) then
    begin EditLoadFile := AnsiString('не вдалось прочитати ') + Path; Exit; end;
  Size := FileSeek(H, Int64(0), fsFromEnd);
  if Size < 0 then
  begin
    FileClose(H);
    EditLoadFile := AnsiString('не вдалось прочитати ') + Path; Exit;
  end;
  if Size > EditFileMax then
  begin
    FileClose(H);
    EditLoadFile := AnsiString('файл завеликий: ') + Path; Exit;
  end;
  FileSeek(H, Int64(0), fsFromBeginning);
  SetLength(Text, Size);
  if Size > 0 then
  begin
    N := FileRead(H, Text[1], Size);
    if N <> Size then
    begin
      FileClose(H);
      EditLoadFile := AnsiString('не вдалось прочитати ') + Path; Exit;
    end;
  end;
  FileClose(H);
  EditSetText(B, Text);
end;

function EditSaveFile(const Path: string; var B: TEditBuf): string;
var
  Target, Tmp, Data: string;
  H: THandle;
  N, Done: LongInt;
  {$IFDEF UNIX}
  St: Stat;
  Link: string;
  I: LongInt;
  {$ENDIF}
begin
  Target := Path;
  {$IFDEF UNIX}
  { посилання лишається посиланням: пишемо в те, на що воно вказує }
  for I := 1 to 16 do
  begin
    Link := FpReadLink(Target);
    if Link = '' then
      Break;
    if Link[1] = '/' then
      Target := Link
    else
      Target := ExtractFilePath(Target) + Link;
  end;
  {$ENDIF}
  Data := EditGetText(B);
  Tmp := Target + '.vy-tmp';
  H := FileCreate(Tmp);
  if H = THandle(-1) then
    begin EditSaveFile := AnsiString('не вдалось створити ') + Tmp; Exit; end;
  Done := 0;
  while Done < Length(Data) do
  begin
    N := FileWrite(H, Data[Done + 1], Length(Data) - Done);
    if N <= 0 then
    begin
      FileClose(H);
      DeleteFile(Tmp);
      EditSaveFile := AnsiString('запис не завершено: ') + Target; Exit;
    end;
    Inc(Done, N);
  end;
  if not FileFlush(H) then
  begin
    FileClose(H);
    DeleteFile(Tmp);
    EditSaveFile := AnsiString('не вдалось скинути на диск: ') + Target; Exit;
  end;
  FileClose(H);
  {$IFDEF UNIX}
  if FpStat(Target, St) = 0 then
    FpChmod(Tmp, St.st_mode and &7777);   { права старого файла лишаються }
  {$ENDIF}
  {$IFDEF WINDOWS}
  DeleteFile(Target);      { Windows не підміняє наявний файл перейменуванням; лише для розробки }
  {$ENDIF}
  if not RenameFile(Tmp, Target) then
  begin
    DeleteFile(Tmp);
    EditSaveFile := AnsiString('не вдалось замінити ') + Target; Exit;
  end;
  EditMarkSaved(B);
  EditSaveFile := '';
end;

end.
