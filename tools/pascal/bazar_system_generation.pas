{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 AHAPXICT }
{
  Покоління системи Bazar: збереження, перемикання й відкат.

  Каталог поколінь DIR:
    DIR/generations/<N>  - незмінний маніфест покоління N (текст
                           bazar_system_manifest, рядок generation=N)
    DIR/current          - номер активного покоління, один рядок

  Нічого не активує в самій системі, не чіпає сховище й не пише в /:
  лише файли цього каталогу. Покоління незмінне: повторний запис того
  самого номера це відмова. Перемикання пишеться через тимчасовий файл і
  перейменування, тож current ніколи не лишається напівзаписаним.
  Відкат веде на previous= з маніфеста активного покоління (як у guix
  system rollback): далі немає куди - відмова.
}
{$mode fpc}{$H+}{$CODEPAGE UTF8}
unit bazar_system_generation;

interface

const
  GenerationManifestMaxBytes = 1024 * 1024;

{ Записати маніфест покоління N у DIR/generations/N. Відмова: N = 0, номер
  уже зайнятий, маніфест без рядка generation=N або з іншим N, завеликий
  маніфест. }
function BazarSystemGenerationSave(const Dir, ManifestText: string;
  Generation: QWord; var ErrorText: string): Boolean;

{ Прочитати маніфест покоління N. }
function BazarSystemGenerationRead(const Dir: string; Generation: QWord;
  var ManifestText, ErrorText: string): Boolean;

{ Активне покоління DIR/current і його маніфест. Немає current - відмова. }
function BazarSystemGenerationCurrent(const Dir: string; var Generation: QWord;
  var ManifestText, ErrorText: string): Boolean;

{ Зробити покоління N активним. Покоління мусить існувати. }
function BazarSystemGenerationSwitch(const Dir: string; Generation: QWord;
  var ErrorText: string): Boolean;

{ Відкат: перейти на previous= з маніфеста активного покоління. }
function BazarSystemGenerationRollback(const Dir: string; var Generation: QWord;
  var ErrorText: string): Boolean;

{ Рядок previous= з тексту маніфеста: none - HasPrevious=False. }
function BazarSystemManifestPrevious(const ManifestText: string;
  var Previous: QWord; var HasPrevious: Boolean;
  var ErrorText: string): Boolean;

implementation

uses
  SysUtils, Classes;

const
  GenerationDirName = 'generations';
  CurrentName = 'current';

function Trimmed(const S: string): string;
begin
  Trimmed := Trim(S);
end;

function GenerationFilePath(const Dir: string; Generation: QWord): string;
begin
  GenerationFilePath := IncludeTrailingPathDelimiter(Dir) +
    GenerationDirName + PathDelim + IntToStr(Int64(Generation));
end;

function CurrentFilePath(const Dir: string): string;
begin
  CurrentFilePath := IncludeTrailingPathDelimiter(Dir) + CurrentName;
end;

{ Номер покоління з рядка: лише десяткові цифри, без знака й пробілів. }
function ParseGeneration(const Text: string; var Value: QWord): Boolean;
var
  I: LongInt;
  Acc: QWord;
begin
  ParseGeneration := False;
  Value := 0;
  if (Length(Text) = 0) or (Length(Text) > 19) then
    Exit;
  Acc := 0;
  for I := 1 to Length(Text) do
  begin
    if (Text[I] < '0') or (Text[I] > '9') then
      Exit;
    Acc := Acc * 10 + QWord(Ord(Text[I]) - Ord('0'));
  end;
  Value := Acc;
  ParseGeneration := True;
end;

function BazarSystemManifestPrevious(const ManifestText: string;
  var Previous: QWord; var HasPrevious: Boolean;
  var ErrorText: string): Boolean;
var
  Start, Stop, I: LongInt;
  Line, Value: string;
  Parsed: QWord;
  Seen: Boolean;
begin
  BazarSystemManifestPrevious := False;
  Previous := 0;
  HasPrevious := False;
  ErrorText := '';
  Seen := False;
  Start := 1;
  while Start <= Length(ManifestText) do
  begin
    Stop := Start;
    while (Stop <= Length(ManifestText)) and (ManifestText[Stop] <> #10) do
      Inc(Stop);
    Line := Copy(ManifestText, Start, Stop - Start);
    if Copy(Line, 1, 9) = 'previous=' then
    begin
      if Seen then
      begin
        ErrorText := 'маніфест містить два рядки previous=';
        Exit;
      end;
      Seen := True;
      Value := Trimmed(Copy(Line, 10, Length(Line) - 9));
      if Value = 'none' then
      begin
        HasPrevious := False;
        Previous := 0;
      end
      else if ParseGeneration(Value, Parsed) and (Parsed > 0) then
      begin
        HasPrevious := True;
        Previous := Parsed;
      end
      else
      begin
        ErrorText := 'рядок previous= не число й не none: ' + Value;
        Exit;
      end;
    end;
    Start := Stop + 1;
  end;
  if not Seen then
  begin
    ErrorText := 'маніфест без рядка previous=';
    Exit;
  end;
  BazarSystemManifestPrevious := True;
end;

function BazarSystemGenerationRead(const Dir: string; Generation: QWord;
  var ManifestText, ErrorText: string): Boolean;
var
  Path: string;
  F: TFileStream;
  Size: Int64;
  Buffer: AnsiString;
begin
  BazarSystemGenerationRead := False;
  ManifestText := '';
  ErrorText := '';
  if Generation = 0 then
  begin
    ErrorText := 'номер покоління має бути >= 1';
    Exit;
  end;
  Path := GenerationFilePath(Dir, Generation);
  if not FileExists(Path) then
  begin
    ErrorText := 'покоління ' + IntToStr(Int64(Generation)) + ' немає: ' + Path;
    Exit;
  end;
  F := TFileStream.Create(Path, fmOpenRead);
  Size := F.Size;
  if Size > GenerationManifestMaxBytes then
  begin
    F.Free;
    ErrorText := 'маніфест покоління завеликий: ' + Path;
    Exit;
  end;
  SetLength(Buffer, Size);
  if Size > 0 then
    F.ReadBuffer(Buffer[1], Size);
  F.Free;
  ManifestText := Buffer;
  BazarSystemGenerationRead := True;
end;

function BazarSystemGenerationSave(const Dir, ManifestText: string;
  Generation: QWord; var ErrorText: string): Boolean;
var
  Path, GenerationDir: string;
  ManifestGeneration: QWord;
  F: TFileStream;
  Start, Stop: LongInt;
  Line, Value: string;
  Seen: Boolean;
begin
  BazarSystemGenerationSave := False;
  ErrorText := '';
  if Generation = 0 then
  begin
    ErrorText := 'номер покоління має бути >= 1';
    Exit;
  end;
  if Length(ManifestText) > GenerationManifestMaxBytes then
  begin
    ErrorText := 'маніфест завеликий';
    Exit;
  end;
  { Маніфест мусить називати саме це покоління. }
  Seen := False;
  ManifestGeneration := 0;
  Start := 1;
  while Start <= Length(ManifestText) do
  begin
    Stop := Start;
    while (Stop <= Length(ManifestText)) and (ManifestText[Stop] <> #10) do
      Inc(Stop);
    Line := Copy(ManifestText, Start, Stop - Start);
    if Copy(Line, 1, 11) = 'generation=' then
    begin
      Seen := True;
      Value := Trimmed(Copy(Line, 12, Length(Line) - 11));
      if not ParseGeneration(Value, ManifestGeneration) then
      begin
        ErrorText := 'рядок generation= не число: ' + Value;
        Exit;
      end;
    end;
    Start := Stop + 1;
  end;
  if not Seen then
  begin
    ErrorText := 'маніфест без рядка generation=';
    Exit;
  end;
  if ManifestGeneration <> Generation then
  begin
    ErrorText := 'маніфест називає покоління ' +
      IntToStr(Int64(ManifestGeneration)) + ', а зберігається ' +
      IntToStr(Int64(Generation));
    Exit;
  end;
  GenerationDir := IncludeTrailingPathDelimiter(Dir) + GenerationDirName;
  if not ForceDirectories(GenerationDir) then
  begin
    ErrorText := 'не вдалось створити каталог поколінь: ' + GenerationDir;
    Exit;
  end;
  Path := GenerationFilePath(Dir, Generation);
  if FileExists(Path) then
  begin
    ErrorText := 'покоління ' + IntToStr(Int64(Generation)) +
      ' уже є, перезапис заборонено: ' + Path;
    Exit;
  end;
  F := TFileStream.Create(Path, fmCreate);
  if Length(ManifestText) > 0 then
    F.WriteBuffer(ManifestText[1], Length(ManifestText));
  F.Free;
  BazarSystemGenerationSave := True;
end;

function BazarSystemGenerationCurrent(const Dir: string; var Generation: QWord;
  var ManifestText, ErrorText: string): Boolean;
var
  Path: string;
  F: TFileStream;
  Size: Int64;
  Buffer: AnsiString;
  Value: QWord;
begin
  BazarSystemGenerationCurrent := False;
  Generation := 0;
  ManifestText := '';
  ErrorText := '';
  Path := CurrentFilePath(Dir);
  if not FileExists(Path) then
  begin
    ErrorText := 'активного покоління немає: ' + Path;
    Exit;
  end;
  F := TFileStream.Create(Path, fmOpenRead);
  Size := F.Size;
  if Size > 64 then
  begin
    F.Free;
    ErrorText := 'файл current завеликий: ' + Path;
    Exit;
  end;
  SetLength(Buffer, Size);
  if Size > 0 then
    F.ReadBuffer(Buffer[1], Size);
  F.Free;
  if not ParseGeneration(Trimmed(Buffer), Value) or (Value = 0) then
  begin
    ErrorText := 'файл current не номер покоління: ' + Buffer;
    Exit;
  end;
  Generation := Value;
  if not BazarSystemGenerationRead(Dir, Generation, ManifestText, ErrorText) then
  begin
    Generation := 0;
    Exit;
  end;
  BazarSystemGenerationCurrent := True;
end;

function BazarSystemGenerationSwitch(const Dir: string; Generation: QWord;
  var ErrorText: string): Boolean;
var
  ManifestText, Path, TmpPath, Text: string;
  F: TFileStream;
begin
  BazarSystemGenerationSwitch := False;
  ErrorText := '';
  if not BazarSystemGenerationRead(Dir, Generation, ManifestText, ErrorText) then
    Exit;
  Path := CurrentFilePath(Dir);
  TmpPath := Path + '.tmp';
  Text := IntToStr(Int64(Generation)) + #10;
  F := TFileStream.Create(TmpPath, fmCreate);
  F.WriteBuffer(Text[1], Length(Text));
  F.Free;
  if not RenameFile(TmpPath, Path) then
  begin
    DeleteFile(TmpPath);
    ErrorText := 'не вдалось записати ' + Path;
    Exit;
  end;
  BazarSystemGenerationSwitch := True;
end;

function BazarSystemGenerationRollback(const Dir: string; var Generation: QWord;
  var ErrorText: string): Boolean;
var
  Current, Previous: QWord;
  ManifestText: string;
  HasPrevious: Boolean;
begin
  BazarSystemGenerationRollback := False;
  Generation := 0;
  ErrorText := '';
  if not BazarSystemGenerationCurrent(Dir, Current, ManifestText, ErrorText) then
    Exit;
  if not BazarSystemManifestPrevious(ManifestText, Previous, HasPrevious,
    ErrorText) then
    Exit;
  if not HasPrevious then
  begin
    ErrorText := 'покоління ' + IntToStr(Int64(Current)) +
      ' перше: відкотитись нема куди';
    Exit;
  end;
  if not BazarSystemGenerationSwitch(Dir, Previous, ErrorText) then
    Exit;
  Generation := Previous;
  BazarSystemGenerationRollback := True;
end;

end.
