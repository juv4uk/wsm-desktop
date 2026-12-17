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
function HasForbiddenCall(const Text: string): Boolean;
var
  Lines: TStringList;
  I: Integer;
  S, W: string;
begin
  Result := False;
  Lines := TStringList.Create;
  try
    Lines.Text := Text;
    for I := 0 to Lines.Count - 1 do
    begin
      S := TrimLeft(Lines[I]);
      if S = '' then Continue;
      W := LowerCase(Copy(S, 1, 7));
      if (W = 'guix') or (W = 'python') then Exit(True);
      if LowerCase(Copy(S, 1, 6)) = 'python' then Exit(True);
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

{ Корінь репозиторію.

  Тест запускають як `make -C tools/pascal ...`, тому поточна тека —
  tools/pascal, а не корінь. Шукаємо вгору теку, у якій лежить
  scripts/build-fpc-system.sh. Без цього тест «проходить» лише тоді,
  коли його запустили з кореня, а в CI падає на всіх перевірках. }
function FindRoot: string;
var
  Dir, Parent: string;
  I: LongInt;
begin
  Dir := IncludeTrailingPathDelimiter(GetCurrentDir);
  for I := 1 to 6 do
  begin
    if FileExists(Dir + 'scripts' + PathDelim + 'build-fpc-system.sh') then
      Exit(Dir);
    Parent := ExtractFileDir(ExcludeTrailingPathDelimiter(Dir));
    if (Parent = '') or (Parent = Dir) then Break;
    Dir := IncludeTrailingPathDelimiter(Parent);
  end;
  Result := '';
end;

var
  Script, Makefile, Doc, Root: string;
begin
  Fails := 0;
  Checks := 0;
  WriteLn('== Контракт збірки системи без Guix ==');

  Root := FindRoot;
  Check('корінь репозиторію знайдено', Root <> '');
  if Root <> '' then
    SetCurrentDir(Root);

  Script := ReadWhole('scripts/build-fpc-system.sh');
  Makefile := ReadWhole('Makefile');
  Doc := ReadWhole('docs/FPC-ONLY-BUILD.md');

  Check('скрипт збірки існує', FileExists('scripts/build-fpc-system.sh'));
  Check('документ існує', FileExists('docs/FPC-ONLY-BUILD.md'));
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
