{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{$codepage utf8}
program wsm_wasi_files_selftest;
{$mode objfpc}{$H+}
uses
  SysUtils, Classes, vy_wasm, vy_wasi, wsm_wasi_files,
  fpwidestring, cpkoi8_u;

const
  Koi8uCodePage = 21866;

type
  TKoi8UString = type AnsiString(21866);

var
  F: TWasiFiles;
  H: TWasiHost;
  Inst: TWasmInst;
  Fails, Checks: LongInt;
  Fd, N: LongInt;
  D: RawByteString;
  ReadRaw, NRead: AnsiString;
  RawText: RawByteString;
  Root, ErrText, FileName: string;
  T: TStringList;
  Stream: TFileStream;
  Utf8Title: UTF8String;
  OriginalTitle, DecodedTitle: UnicodeString;
  Koi8Title, ReadTitle: TKoi8UString;

procedure Check(const N: string; C: Boolean);
begin
  Inc(Checks);
  if C then WriteLn('  PASS  ', N)
  else begin WriteLn('  FAIL  ', N); Inc(Fails); end;
end;

function Hx(const S: string): AnsiString;
var
  K, V, N: LongInt;
  C: Char;
begin
  Result := '';
  V := 0;
  N := 0;
  for K := 1 to Length(S) do
  begin
    C := S[K];
    case C of
      '0'..'9': V := V * 16 + Ord(C) - 48;
      'A'..'F': V := V * 16 + Ord(C) - 55;
      'a'..'f': V := V * 16 + Ord(C) - 87;
    else
      Continue;
    end;
    Inc(N);
    if N = 2 then
    begin
      Result := Result + Char(V);
      V := 0;
      N := 0;
    end;
  end;
end;

function HexDwordLE(V: LongWord): string;
var
  K: LongInt;
begin
  Result := '';
  for K := 0 to 3 do
    Result := Result + IntToHex((V shr (K * 8)) and $FF, 2) + ' ';
end;

function DecodeLe32(const S: AnsiString): LongWord;
begin
  Result := 0;
  if Length(S) <> 4 then Exit;
  Result := LongWord(Byte(S[1])) or
    (LongWord(Byte(S[2])) shl 8) or
    (LongWord(Byte(S[3])) shl 16) or
    (LongWord(Byte(S[4])) shl 24);
end;

function Koi8uReadModule(TextLength: LongInt): AnsiString;
const
  WasiModule = '77 61 73 69 5F 73 6E 61 70 73 68 6F 74 5F ' +
    '70 72 65 76 69 65 77 31 ';
begin
  { Guest _start calls fd_read(3, iov@0, 1, nread@16), then proc_exit(0).
    The initial iovec points at guest memory 32 and requests the title length.
    This exercises the real WASM interpreter and the WASI file-read import. }
  Result :=
    Hx('00 61 73 6D 01 00 00 00 ' +
       '01 10 03 ' +
       '60 04 7F 7F 7F 7F 01 7F ' +
       '60 01 7F 00 ' +
       '60 00 00 ' +
       '02 45 02 ' +
       '16 ' + WasiModule + '07 66 64 5F 72 65 61 64 00 00 ' +
       '16 ' + WasiModule + '09 70 72 6F 63 5F 65 78 69 74 00 01 ' +
       '03 02 01 02 ' +
       '05 03 01 00 01 ' +
       '07 13 02 06 5F 73 74 61 72 74 00 02 ' +
       '06 6D 65 6D 6F 72 79 02 00 ' +
       '0A 13 01 11 ' +
       '00 ' +
       '41 03 41 00 41 01 41 10 10 00 1A ' +
       '41 00 10 01 0B ' +
       '0B 0E 01 00 41 00 0B 08 20 00 00 00 ' +
       HexDwordLE(LongWord(TextLength)));
end;

begin
  Fails := 0;
  Checks := 0;
  Root := '/tmp/wsm-files-test';
  ForceDirectories(Root);

  { Create a real KOI8-U file using the stock FPC mapping/manager.
    No project-owned conversion table or hard-coded expected byte sequence. }
  SetMultiByteConversionCodePage(Koi8uCodePage);
  Utf8Title :=
    'Українська абетка: АБВГҐДЕЄЖЗИІЇЙКЛМНОПРСТУФХЦЧШЩЬЮЯ / ' +
    'абвгґдеєжзиіїйклмнопрстуфхцчшщьюя';
  OriginalTitle := UnicodeString(Utf8Title);
  Koi8Title := OriginalTitle;
  Check(StringCodePage(Koi8Title) = Koi8uCodePage,
    'штатний FPC створює рядок з профілем KOI8-U / CP21866');
  Check(Length(Koi8Title) = Length(OriginalTitle),
    'кожна українська літера займає один байт у KOI8-U');
  Check(Length(Koi8Title) < Length(Utf8Title),
    'KOI8-U займає менше місця за UTF-8 для українського тексту');
  WriteLn(Format('Розмір тексту: UTF-8=%d байт; KOI8-U=%d байт; економія=%d байт',
    [Length(Utf8Title), Length(Koi8Title),
     Length(Utf8Title) - Length(Koi8Title)]));

  FileName := IncludeTrailingPathDelimiter(Root) + 'ukrainian.txt';
  Stream := TFileStream.Create(FileName, fmCreate);
  try
    Stream.WriteBuffer(Koi8Title[1], Length(Koi8Title));
  finally
    Stream.Free;
  end;

  { Run guest WebAssembly code: it performs WASI fd_read from the file
    capability and records the number of bytes it actually received. }
  H := Default(TWasiHost);
  Check('хост видає файлову capability', WasiHostGrantDir(H, Root));
  Fd := WasiFileOpen(H.Files, 'ukrainian.txt');
  Check('KOI8-U файл відкривається для гостьової програми', Fd >= 3);
  ErrText := WasiRun(Koi8uReadModule(Length(Koi8Title)), [], 10000, Inst, H);
  Check('WASM програма виконує fd_read без trap', ErrText = '');
  Check('гостьова програма завершується з кодом 0',
    H.Exited and (H.ExitCode = 0));
  Check('fd_read передає очікувану кількість символів',
    WasmMemRead(Inst, 16, 4, NRead) and
    (DecodeLe32(NRead) = LongWord(Length(Koi8Title))));

  { Interpret guest memory as KOI8-U and run the official FPC mapping back
    to Unicode. The assertion is semantic text equality, not byte equality. }
  Check('гостьова пам’ять доступна після виконання',
    WasmMemRead(Inst, 32, Length(Koi8Title), ReadRaw));
  RawText := ReadRaw;
  SetCodePage(RawText, Koi8uCodePage, False);
  ReadTitle := RawText;
  DecodedTitle := UnicodeString(ReadTitle);
  Check('FPC декодує прочитаний текст як повну українську абетку',
    DecodedTitle = OriginalTitle);
  Check('зворотне UTF-8 подання зберігає зміст',
    UTF8Encode(DecodedTitle) = Utf8Title);

  Check('закриття дескриптора', WasiFileClose(H.Files, Fd) = 0);
  WasiFilesCloseAll(H.Files);

  { Retain the existing capability/sandbox regression checks. }
  T := TStringList.Create;
  T.Text := 'привіт' + #10;
  T.SaveToFile(Root + '/a.txt');
  T.Free;

  WasiFilesInit(F, Root);
  WriteLn('== Таблиця файлів WASI ==');

  Fd := WasiFileOpen(F, 'a.txt');
  Check('відкритий дескриптор має відкритий запис', WasiFileIsOpen(F, Fd));
  Check('відкриття дає дескриптор >= 3', Fd >= 3);
  N := WasiFileRead(F, Fd, 100, D);
  Check('прочитано 13 байт', N = 13);
  Check('вміст правильний', D = 'привіт' + #10);
  Check('повторне читання — 0', WasiFileRead(F, Fd, 100, D) = 0);
  Check('seek на 0', WasiFileSeek(F, Fd, 0, 0) = 0);
  Check('після seek читається знову', WasiFileRead(F, Fd, 100, D) = 13);
  Check('закриття', WasiFileClose(F, Fd) = 0);
  Check('після закриття — помилка', WasiFileRead(F, Fd, 10, D) < 0);
  Check('закритий дескриптор не є відкритим', not WasiFileIsOpen(F, Fd));

  Check('вихід за корінь — відмова',
    WasiFileOpen(F, '../etc/passwd') < 0);
  Check('абсолютний — відмова', WasiFileOpen(F, '/etc/passwd') < 0);
  Check('немає файлу — відмова', WasiFileOpen(F, 'nope.txt') < 0);

  WasiFilesCloseAll(F);

  { неініціалізована таблиця не має нічого відкривати }
  { Default() обнуляє коректно, зокрема керовані поля. FillChar тут
    не годиться: він псує посилання на рядок, і падіння сталось би
    при завершенні програми, а не в перевірці. }
  F := Default(TWasiFiles);
  Check('сміття в таблиці — відмова, не падіння',
    WasiFileOpen(F, 'a.txt') < 0);
  Check('читання зі сміття — відмова',
    WasiFileRead(F, 3, 10, D) < 0);

  { видача теки через хост }
  H := Default(TWasiHost);
  Check('видача наявної теки', WasiHostGrantDir(H, Root));
  Check('корінь встановлено', H.Files.Root = Root);
  Check('видача не-теки — відмова', not WasiHostGrantDir(H, Root + '/nope'));

  { Запис шляху сам по собі не видає файлову capability. }
  H := Default(TWasiHost);
  H.Files.Root := '/tmp/нема-такої-теки-xyz';
  Check('неіснуючий корінь не відкриває path_open',
    WasiResolve(@H, 'wasi_snapshot_preview1', 'path_open') < 0);
  Check('неіснуючий корінь не відкриває fd_tell',
    WasiResolve(@H, 'wasi_snapshot_preview1', 'fd_tell') < 0);
  H.Files.Root := Root;
  Check('запис наявного кореня без ініціалізації не видає path_open',
    WasiResolve(@H, 'wasi_snapshot_preview1', 'path_open') < 0);
  Check('запис наявного кореня без ініціалізації не видає fd_tell',
    WasiResolve(@H, 'wasi_snapshot_preview1', 'fd_tell') < 0);
  Check('явна видача кореня ініціалізує capability', WasiHostGrantDir(H, Root));
  Check('ініціалізований корінь визнається capability', WasiFilesHasRoot(H.Files));
  Check('виданий корінь відкриває path_open',
    WasiResolve(@H, 'wasi_snapshot_preview1', 'path_open') >= 0);
  Check('виданий корінь відкриває fd_tell',
    WasiResolve(@H, 'wasi_snapshot_preview1', 'fd_tell') >= 0);
  WriteLn;
  WriteLn(Format('Перевірок: %d, провалів: %d', [Checks, Fails]));
  if Fails > 0 then begin WriteLn('РЕЗУЛЬТАТ: FAIL'); Halt(1); end;
  WriteLn('РЕЗУЛЬТАТ: OK');
end.
