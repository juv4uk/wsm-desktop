{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Читання й запис файлів KOI8-U для буфера редактора (#1472). Байти читаються й пишуться
  дослівно; цей модуль не вгадує UTF-8 і не перекодовує. Зовнішні UTF-8 формати мають
  проходити окремий адаптер. Запис атомарний: сусідній тимчасовий файл із fsync, потім
  перейменування. Окремо від vy_editbuf, щоб буфер не залежав від файлової системи.
}
unit vy_editfile;

{$mode objfpc}{$H+}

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
  F: TFileStream;
  Text: TKoi8UString;
  {$IFDEF UNIX}
  St: Stat;
  {$ENDIF}
begin
  Result := '';
  {$IFDEF UNIX}
  { канал чи пристрій замість файла підвісив би систему }
  if (FpStat(Path, St) <> 0) or not FpS_ISREG(St.st_mode) then
    Exit('не звичайний файл: ' + Path);
  {$ENDIF}
  Text := '';
  try
    F := TFileStream.Create(Path, fmOpenRead or fmShareDenyNone);
    try
      if F.Size > EditFileMax then
        Exit('файл завеликий: ' + Path);
      SetLength(Text, F.Size);
      if F.Size > 0 then
        F.ReadBuffer(Text[1], F.Size);
    finally
      F.Free;
    end;
  except
    on E: Exception do
      Exit('не вдалось прочитати ' + Path + ': ' + E.Message);
  end;
  EditSetText(B, Text);
end;

function EditSaveFile(const Path: string; var B: TEditBuf): string;
var
  Target, Tmp: string;
  Data: TKoi8UString;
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
    Exit('не вдалось створити ' + Tmp);
  Done := 0;
  while Done < Length(Data) do
  begin
    N := FileWrite(H, Data[Done + 1], Length(Data) - Done);
    if N <= 0 then
    begin
      FileClose(H);
      DeleteFile(Tmp);
      Exit('запис не завершено: ' + Target);
    end;
    Inc(Done, N);
  end;
  if not FileFlush(H) then
  begin
    FileClose(H);
    DeleteFile(Tmp);
    Exit('не вдалось скинути на диск: ' + Target);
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
    Exit('не вдалось замінити ' + Target);
  end;
  EditMarkSaved(B);
  Result := '';
end;

end.
