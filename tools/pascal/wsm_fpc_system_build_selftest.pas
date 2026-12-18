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
  WriteLn('== '#$EB#$CF#$CE#$D4#$D2#$C1#$CB#$D4' '#$DA#$C2#$A6#$D2#$CB#$C9' '#$D3#$C9#$D3#$D4#$C5#$CD#$C9' '#$C2#$C5#$DA' Guix ==');

  Script := ReadWhole('scripts/build-fpc-system.sh');
  Makefile := ReadWhole('Makefile');
  Doc := ReadWhole('docs/FPC-ONLY-BUILD.md');

  Check(#$D3#$CB#$D2#$C9#$D0#$D4' '#$DA#$C2#$A6#$D2#$CB#$C9' '#$A6#$D3#$CE#$D5#$A4'', FileExists('scripts/build-fpc-system.sh'));
  Check(#$C4#$CF#$CB#$D5#$CD#$C5#$CE#$D4' '#$A6#$D3#$CE#$D5#$A4'', FileExists('docs/FPC-ONLY-BUILD.md'));
  Check('Makefile '#$CD#$C1#$A4' '#$C3#$A6#$CC#$D8' fpc-system', Has(Makefile, 'fpc-system:'));
  Check('Makefile '#$D0#$CF#$D3#$C9#$CC#$C1#$A4#$D4#$D8#$D3#$D1' '#$CE#$C1' '#$C4#$CF#$CB#$D5#$CD#$C5#$CE#$D4'', Has(Makefile, 'FPC-ONLY-BUILD.md'));
  Check(#$C3#$A6#$CC#$D8' '#$CF#$C7#$CF#$CC#$CF#$DB#$C5#$CE#$C1' '#$D7' .PHONY', PhonyHasTarget(Makefile, 'fpc-system'));

  Check(#$C2#$C5#$D2#$C5' '#$CE#$C1#$D4#$C9#$D7#$CE#$C9#$CA' FPC '#$DA#$CD#$A6#$CE#$CE#$CF#$C0'', Has(Script, 'FPC_BIN=${FPC:-fpc}'));
  Check(#$C2#$C5#$D2#$C5' '#$D7#$C2#$D5#$C4#$CF#$D7#$C1#$CE#$C9#$CA' '#$CB#$CF#$CD#$D0#$A6#$CC#$D1#$D4#$CF#$D2'', Has(Script, 'EMBEDDED_COMPILER=${FPC_COMPILER:-}'));
  Check(#$C2#$C5#$D2#$C5' '#$D7#$C2#$D5#$C4#$CF#$D7#$C1#$CE#$C9#$CA' RTL', Has(Script, 'EMBEDDED_RTL=${FPC_RTL:-}'));
  Check(#$D7#$C9#$CD#$C1#$C7#$C1#$A4' '#$CE#$C1#$D4#$C9#$D7#$CE#$C9#$CA' FPC 3.3.1',
    Has(Script, 'native FPC 3.3.1 is required'));
  Check(#$D7#$C9#$CD#$C1#$C7#$C1#$A4' ppcrossx64',
    Has(Script, 'FPC_COMPILER must point to ppcrossx64'));
  Check(#$D7#$C9#$CD#$C1#$C7#$C1#$A4' x86_64-embedded RTL',
    Has(Script, 'FPC_RTL must point to the x86_64-embedded RTL'));

  Check(#$DA#$C2#$C9#$D2#$C1#$A4' tools/pascal',
    Has(Script, 'make -C "$ROOT/tools/pascal" clean all'));
  Check(#$DA#$C2#$C9#$D2#$C1#$A4' ui', Has(Script, 'make -C "$ROOT/ui" clean all'));
  Check(#$DA#$C2#$C9#$D2#$C1#$A4' '#$CF#$C2#$D2#$C1#$DA' '#$D1#$C4#$D2#$C1'',
    Has(Script, 'bash "$ROOT/kernel/build-uefi-image.sh" "$OUT/kernel"'));
  Check(#$CE#$C1#$DA#$C9#$D7#$C1#$A4' '#$CF#$C2#$D2#$C1#$DA'', Has(Script, 'wsm-k0-uefi.img'));
  Check(#$D3#$CB#$CC#$C1#$C4#$C1#$A4' SHA256SUMS', Has(Script, 'SHA256SUMS'));

  Check(#$CE#$C5' '#$CB#$CC#$C9#$DE#$C5' Guix '#$A6' '#$CE#$C5' '#$CB#$CC#$C9#$DE#$C5' Python', not HasForbiddenCall(Script));
  Check(#$C4#$CF#$CB#$D5#$CD#$C5#$CE#$D4' '#$CB#$C1#$D6#$C5' '#$D0#$D2#$CF' '#$D7#$A6#$C4#$D3#$D5#$D4#$CE#$A6#$D3#$D4#$D8' Guix', Has(Doc, 'GNU Guix'));
  Check(#$C4#$CF#$CB#$D5#$CD#$C5#$CE#$D4' '#$CB#$C1#$D6#$C5', '#$DD#$CF' Guix '#$A6' Python '#$CE#$C5' '#$D7#$C9#$CB#$CC#$C9#$CB#$C1#$C0#$D4#$D8#$D3#$D1'',
    Has(Doc, 'Guix, Python'));

  Check('SENS package-model FPC reference', RunSelfTest = 0);

  WriteLn;
  WriteLn(#$F0#$C5#$D2#$C5#$D7#$A6#$D2#$CF#$CB': ', Checks, ', '#$D0#$D2#$CF#$D7#$C1#$CC#$A6#$D7': ', Fails);
  if Fails > 0 then
  begin
    WriteLn(#$F2#$E5#$FA#$F5#$EC#$F8#$F4#$E1#$F4': FAIL');
    Halt(1);
  end;
  WriteLn(#$F2#$E5#$FA#$F5#$EC#$F8#$F4#$E1#$F4': OK');
end.
