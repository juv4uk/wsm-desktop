{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Контракт зб╕рки системи без Guix ╕ без Python.

  Зам╕ню╓ tests/test_fpc_system_build.py: той самий наб╕р перев╕рок,
  але на FPC, бо бюджет Python у репозитор╕╖ лише зменшу╓ться
  (scripts/check-python-budget.sh, tools/python-budget.txt).

  Перев╕ря╓ться не "чи гарний скрипт", а р╕вно те, що об╕ця╓ назва:
  що точка входу ╕сну╓, що вона вимага╓ обидва комп╕лятори, що вона
  збира╓ вс╕ три шари ╕ що вона не кличе Guix чи Python.

  Тексти шукаю лише латиницею: кириличн╕ л╕терали в FPC залежать в╕д
  кодово╖ стор╕нки й можуть тихо стати "?", а перев╕рка тод╕ завжди
  хибна. Латиниц╕ в цих рядках досить, щоб в╕др╕знити наявне в╕д
  в╕дсутнього. }

program wsm_fpc_system_build_selftest;

{$mode objfpc}{$H+}{$IFDEF WSM_CODEPAGE_KOI8U}{$codepage KOI8-U}{$ENDIF}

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

{ Чи ╓ рядок, що почина╓ться (п╕сля проб╕л╕в) з guix або python. }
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

{ Чи м╕стить рядок .PHONY ц╕ль fpc-system. }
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

var
  Script, Makefile, Doc: string;
begin
  Fails := 0;
  Checks := 0;
  WriteLn('== Контракт зб╕рки системи без Guix ==');

  Script := ReadWhole('scripts/build-fpc-system.sh');
  Makefile := ReadWhole('Makefile');
  Doc := ReadWhole('docs/FPC-ONLY-BUILD.md');

  Check('скрипт зб╕рки ╕сну╓', FileExists('scripts/build-fpc-system.sh'));
  Check('документ ╕сну╓', FileExists('docs/FPC-ONLY-BUILD.md'));
  Check('Makefile ма╓ ц╕ль fpc-system', Has(Makefile, 'fpc-system:'));
  Check('Makefile посила╓ться на документ', Has(Makefile, 'FPC-ONLY-BUILD.md'));
  Check('ц╕ль оголошена в .PHONY', PhonyHasTarget(Makefile, 'fpc-system'));

  Check('бере нативний FPC зм╕нною', Has(Script, 'FPC_BIN=${FPC:-fpc}'));
  Check('бере вбудований комп╕лятор', Has(Script, 'EMBEDDED_COMPILER=${FPC_COMPILER:-}'));
  Check('бере вбудований RTL', Has(Script, 'EMBEDDED_RTL=${FPC_RTL:-}'));
  Check('вимага╓ нативний FPC 3.3.1',
    Has(Script, 'native FPC 3.3.1 is required'));
  Check('вимага╓ ppcrossx64',
    Has(Script, 'FPC_COMPILER must point to ppcrossx64'));
  Check('вимага╓ x86_64-embedded RTL',
    Has(Script, 'FPC_RTL must point to the x86_64-embedded RTL'));

  Check('збира╓ tools/pascal',
    Has(Script, 'make -C "$ROOT/tools/pascal" clean all'));
  Check('збира╓ ui', Has(Script, 'make -C "$ROOT/ui" clean all'));
  Check('збира╓ образ ядра',
    Has(Script, 'bash "$ROOT/kernel/build-uefi-image.sh" "$OUT/kernel"'));
  Check('назива╓ образ', Has(Script, 'wsm-k0-uefi.img'));
  Check('склада╓ SHA256SUMS', Has(Script, 'SHA256SUMS'));

  Check('не кличе Guix ╕ не кличе Python', not HasForbiddenCall(Script));
  Check('документ каже про в╕дсутн╕сть Guix', Has(Doc, 'GNU Guix'));
  Check('документ каже, що Guix ╕ Python не викликаються',
    Has(Doc, 'Guix, Python'));

  Check('SENS package-model FPC reference', RunSelfTest = 0);

  WriteLn;
  WriteLn('Перев╕рок: ', Checks, ', провал╕в: ', Fails);
  if Fails > 0 then
  begin
    WriteLn('РЕЗУЛЬТАТ: FAIL');
    Halt(1);
  end;
  WriteLn('РЕЗУЛЬТАТ: OK');
end.
