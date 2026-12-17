{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Контракт збірки системи без Guix і без Python.

  Замінює tests/test_fpc_system_build.py: той самий набір перевірок,
  але на FPC, бо бюджет Python у репозиторії лише зменшується
  (scripts/check-python-budget.sh, tools/python-budget.txt).

  Перевіряється не «чи гарний скрипт», а рівно те, що обіцяє назва:
  що точка входу існує, що вона вимагає обидва компілятори, що вона
  збирає всі три шари і що вона не кличе Guix чи Python.

  Тексти шукаю лише латиницею: кириличні літерали в FPC залежать від
  кодової сторінки й можуть тихо стати «?», а перевірка тоді завжди
  хибна. Латиниці в цих рядках досить, щоб відрізнити наявне від
  відсутнього. }

program wsm_fpc_system_build_selftest;

{$mode objfpc}{$H+}

uses SysUtils, Classes, wsm_sens_package_model;

var
  Fails, Checks: LongInt;

procedure Check(const Name: string; Ok: Boolean);
begin
  Inc(Checks);
  if Ok then
    WriteLn('  PASS  ', Name)
  else
  begin
    WriteLn('  FAIL  ', Name);
    Inc(Fails);
  end;
end;

function ReadWhole(const Path: string): string;
var
  F: TFileStream;
begin
  Result := '';
  if not FileExists(Path) then Exit;
  F := TFileStream.Create(Path, fmOpenRead or fmShareDenyNone);
  try
    if F.Size > 0 then
    begin
      SetLength(Result, F.Size);
      F.ReadBuffer(Result[1], F.Size);
    end;
  finally
    F.Free;
  end;
end;

function Has(const Hay, Needle: string): Boolean;
begin
  Result := Pos(Needle, Hay) > 0;
end;

{ Чи є рядок, що починається (після пробілів) з guix або python. }
function StartsWithCommand(const Text, Command: AnsiString): Boolean;
var
  N: Integer;
  NextChar: Char;
begin
  Result := False;
  N := Length(Command);
  if LowerCase(Copy(Text, 1, N)) <> Command then Exit;
  if Length(Text) = N then Exit(True);
  NextChar := Text[N + 1];
  Result := (NextChar <= ' ') or (NextChar in [';', '|', '&', '.']);
end;

function HasForbiddenCall(const Text: string): Boolean;
var
  Lines: TStringList;
  I: Integer;
  S: string;
begin
  Result := False;
  Lines := TStringList.Create;
  try
    Lines.Text := Text;
    for I := 0 to Lines.Count - 1 do
    begin
      S := TrimLeft(Lines[I]);
      if S = '' then Continue;
      if StartsWithCommand(S, 'guix')
        or StartsWithCommand(S, 'python')
        or StartsWithCommand(S, 'python3') then Exit(True);
    end;
  finally
    Lines.Free;
  end;
end;

{ Чи містить рядок .PHONY ціль fpc-system. }
function PhonyHasTarget(const Makefile, Target: string): Boolean;
var
  Lines: TStringList;
  I: Integer;
  S: string;
begin
  Result := False;
  Lines := TStringList.Create;
  try
    Lines.Text := Makefile;
    for I := 0 to Lines.Count - 1 do
    begin
      S := Lines[I];
      if Copy(S, 1, 7) <> '.PHONY:' then Continue;
      if Pos(Target, S) > 0 then Exit(True);
    end;
  finally
    Lines.Free;
  end;
end;

function RepositoryRoot: AnsiString;
var
  ExecutablePath, RootPath: AnsiString;
begin
  ExecutablePath := ExpandFileName(ParamStr(0));
  { Команда запускає програму з кореня репозиторію; від tools/pascal/ треба піднятися на два рівні. }
  RootPath := ExpandFileName(
    ExtractFilePath(ExecutablePath) + '..' + PathDelim + '..');
  Result := IncludeTrailingPathDelimiter(RootPath);
end;

var
  Root, ScriptPath, MakefilePath, DocPath: AnsiString;
  Script, Makefile, Doc: string;
begin
  Fails := 0;
  Checks := 0;
  WriteLn('== Контракт збірки системи без Guix ==');

  { Workflow запускає ціль через make -C tools/pascal, тому шляхи
    визначаються від розташування executable, а не поточної теки. }
  Root := RepositoryRoot;
  ScriptPath := Root + 'scripts' + PathDelim + 'build-fpc-system.sh';
  MakefilePath := Root + 'Makefile';
  DocPath := Root + 'docs' + PathDelim + 'FPC-ONLY-BUILD.md';

  WriteLn('Корінь репозиторію: ', Root);
  Check('корінь репозиторію визначено', FileExists(Root + 'README.md'));
  Script := ReadWhole(ScriptPath);
  Makefile := ReadWhole(MakefilePath);
  Doc := ReadWhole(DocPath);

  Check('скрипт збірки існує', FileExists(ScriptPath));
  Check('документ існує', FileExists(DocPath));
  Check('Makefile має ціль fpc-system', Has(Makefile, 'fpc-system:'));
  Check('Makefile посилається на документ', Has(Makefile, 'FPC-ONLY-BUILD.md'));
  Check('ціль оголошена в .PHONY', PhonyHasTarget(Makefile, 'fpc-system'));

  Check('бере нативний FPC змінною', Has(Script, 'FPC_BIN=${FPC:-fpc}'));
  Check('бере вбудований компілятор', Has(Script, 'EMBEDDED_COMPILER=${FPC_COMPILER:-}'));
  Check('бере вбудований RTL', Has(Script, 'EMBEDDED_RTL=${FPC_RTL:-}'));
  Check('вимагає нативний FPC 3.3.1',
    Has(Script, 'native FPC 3.3.1 is required'));
  Check('вимагає ppcrossx64',
    Has(Script, 'FPC_COMPILER must point to ppcrossx64'));
  Check('вимагає x86_64-embedded RTL',
    Has(Script, 'FPC_RTL must point to the x86_64-embedded RTL'));

  Check('збирає tools/pascal',
    Has(Script, 'make -C "$ROOT/tools/pascal" clean all'));
  Check('збирає ui', Has(Script, 'make -C "$ROOT/ui" clean all'));
  Check('збирає образ ядра',
    Has(Script, 'bash "$ROOT/kernel/build-uefi-image.sh" "$OUT/kernel"'));
  Check('називає образ', Has(Script, 'wsm-k0-uefi.img'));
  Check('складає SHA256SUMS', Has(Script, 'SHA256SUMS'));

  Check('guard rejects a Guix command',
    HasForbiddenCall('  guix time-machine --version'));
  Check('guard rejects a Python command',
    HasForbiddenCall('python -m unittest'));
  Check('guard rejects Python 3 commands',
    HasForbiddenCall('python3 -m unittest'));
  Check('guard allows a different command mentioning Guix',
    not HasForbiddenCall('printf guix'));
  Check('не кличе Guix і не кличе Python', not HasForbiddenCall(Script));
  Check('документ каже про відсутність Guix', Has(Doc, 'GNU Guix'));
  Check('документ каже, що Guix і Python не викликаються',
    Has(Doc, 'Guix, Python'));

  Check('SENS package-model FPC reference', RunSelfTest = 0);

  WriteLn;
  WriteLn('Перевірок: ', Checks, ', провалів: ', Fails);
  if Fails > 0 then
  begin
    WriteLn('РЕЗУЛЬТАТ: FAIL');
    Halt(1);
  end;
  WriteLn('РЕЗУЛЬТАТ: OK');
end.
