{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Самотест розпізнавання Кісточки як компілятора Bazar і відмов збірки. }
{$mode fpc}{$H+}{$CODEPAGE UTF8}
program bazar_kistochka_build_selftest;

uses
  SysUtils, Classes, bazar_kistochka_build, bazar_cpu_build;

var
  Checks, Failures: LongInt;
  Log, ErrorText, CompilerPath, WorkDir, SourceDir, OutputDir,
    UefiFile, UefiSource: string;
  Source: TStringList;
  ExitCode: LongInt;

function IsPe32PlusImage(const Path: string): Boolean;
var
  F: TFileStream;
  DosMagic: array[0..1] of Char;
  PeMagic: array[0..3] of Char;
  PeOffset: LongWord;
  Machine, OptionalMagic: Word;
begin
  IsPe32PlusImage := False;
  if not FileExists(Path) then
    Exit;
  F := TFileStream.Create(Path, fmOpenRead or fmShareDenyWrite);
  if F.Size < 64 then
  begin
    F.Free;
    Exit;
  end;
  F.ReadBuffer(DosMagic, SizeOf(DosMagic));
  if (DosMagic[0] <> 'M') or (DosMagic[1] <> 'Z') then
  begin
    F.Free;
    Exit;
  end;
  F.Position := $3c;
  F.ReadBuffer(PeOffset, SizeOf(PeOffset));
  if (QWord(PeOffset) > QWord(F.Size - 4)) then
  begin
    F.Free;
    Exit;
  end;
  F.Position := PeOffset;
  F.ReadBuffer(PeMagic, SizeOf(PeMagic));
  if (PeMagic[0] <> 'P') or (PeMagic[1] <> 'E') or
     (PeMagic[2] <> #0) or (PeMagic[3] <> #0) then
  begin
    F.Free;
    Exit;
  end;
  F.Position := PeOffset + 4;
  F.ReadBuffer(Machine, SizeOf(Machine));
  F.Position := PeOffset + 24;
  F.ReadBuffer(OptionalMagic, SizeOf(OptionalMagic));
  F.Free;
  IsPe32PlusImage := (Machine = $8664) and (OptionalMagic = $020b);
end;

procedure Check(const Name: string; Condition: Boolean);
begin
  Inc(Checks);
  if Condition then
    WriteLn('PASS: ', Name)
  else
  begin
    Inc(Failures);
    WriteLn(StdErr, 'FAIL: ', Name);
  end;
end;

begin
  Checks := 0;
  Failures := 0;

  Check('kistochka у шляху - Кісточка',
    IsKistochkaCompiler('/usr/bin/kistochka'));
  Check('голе ім''я kistochka - Кісточка', IsKistochkaCompiler('kistochka'));
  Check('kistochka-dbg - Кісточка',
    IsKistochkaCompiler('/tmp/kistochka-dbg'));
  Check('fpc - не Кісточка', not IsKistochkaCompiler('/usr/bin/fpc'));
  Check('порожній шлях - не Кісточка', not IsKistochkaCompiler(''));

  Check('немає теки джерел - відмова',
    not CompileKistochkaProject('/usr/bin/kistochka', '/nonexistent-bazar-src',
      'hello.pas', GetTempDir, 'hello', Log, ErrorText));
  Check('шлях у імені проєкту - відмова',
    not CompileKistochkaProject('/usr/bin/kistochka', GetTempDir,
      '../hello.pas', GetTempDir, 'hello', Log, ErrorText));
  Check('не .pas проєкт - відмова',
    not CompileKistochkaProject('/usr/bin/kistochka', GetTempDir,
      'hello.txt', GetTempDir, 'hello', Log, ErrorText));

  CompilerPath := '';
  if ParamCount > 0 then
    CompilerPath := ParamStr(1);
  Check('справжній бінарник Кісточки передано в backend selftest',
    (CompilerPath <> '') and FileExists(CompilerPath));

  if (CompilerPath <> '') and FileExists(CompilerPath) then
  begin
    WorkDir := GetTempFileName(GetTempDir(False), 'bazar-kistochka-');
    if FileExists(WorkDir) then
      DeleteFile(WorkDir);
    Check('тимчасову теку для компіляції створено',
      ForceDirectories(WorkDir));
    SourceDir := WorkDir + PathDelim + 'src';
    OutputDir := WorkDir + PathDelim + 'out';
    Check('теки джерела й результату створено',
      ForceDirectories(SourceDir) and ForceDirectories(OutputDir));

    Source := TStringList.Create;
    Source.Text :=
      '{$mode fpc}' + LineEnding +
      'program bazar_kistochka_define;' + LineEnding +
      'begin' + LineEnding +
      '{$ifdef WSM_KERNEL}' + LineEnding +
      '  WriteLn(''KERNEL'');' + LineEnding +
      '{$else}' + LineEnding +
      '  WriteLn(''HOST'');' + LineEnding +
      '{$endif}' + LineEnding +
      'end.';
    Source.SaveToFile(SourceDir + PathDelim + 'kernel.pas');
    Source.Free;

    Check('backend збирає пакетний проєкт із WSM_KERNEL',
      CompileKistochkaProjectWithDefines(CompilerPath, SourceDir, 'kernel.pas',
        OutputDir, 'kernel', 'WSM_KERNEL', Log, ErrorText));
    if FileExists(OutputDir + PathDelim + 'kernel') then
    begin
      Check('WSM_KERNEL через Bazar helper обирає kernel branch',
        RunCapture(OutputDir + PathDelim + 'kernel', OutputDir, [], Log,
          ExitCode, ErrorText) and (ExitCode = 0) and (Trim(Log) = 'KERNEL'));
      DeleteFile(OutputDir + PathDelim + 'kernel');
    end
    else
      Check('WSM_KERNEL створив виконуваний kernel-пакет', False);

    UefiSource := SourceDir + PathDelim + 'uefi.pas';
    UefiFile := OutputDir + PathDelim + 'uefi.efi';
    Source := TStringList.Create;
    Source.Text :=
      '{$mode fpc}' + LineEnding +
      'program bazar_kistochka_uefi;' + LineEnding +
      'begin' + LineEnding +
      'end.';
    Source.SaveToFile(UefiSource);
    Source.Free;
    Check('UEFI target helper rejects unknown target',
      not CompileKistochkaProjectWithDefinesForTarget(CompilerPath,
        SourceDir, 'uefi.pas', OutputDir, 'bad-target', '', 'embedded',
        Log, ErrorText));
    Check('UEFI target збирає PE32+ через той самий helper',
      CompileKistochkaProjectWithDefinesForTarget(CompilerPath,
        SourceDir, 'uefi.pas', OutputDir, 'uefi.efi', '', 'uefi',
        Log, ErrorText));
    Check('UEFI output — x86-64 PE32+',
      IsPe32PlusImage(UefiFile));
    DeleteFile(UefiFile);
    DeleteFile(UefiSource);

    Check('backend збирає той самий пакет без define',
      CompileKistochkaProjectWithDefines(CompilerPath, SourceDir, 'kernel.pas',
        OutputDir, 'host', '', Log, ErrorText));
    if FileExists(OutputDir + PathDelim + 'host') then
    begin
      Check('без define через Bazar helper обирається host branch',
        RunCapture(OutputDir + PathDelim + 'host', OutputDir, [], Log,
          ExitCode, ErrorText) and (ExitCode = 0) and (Trim(Log) = 'HOST'));
      DeleteFile(OutputDir + PathDelim + 'host');
    end
    else
      Check('порожній список define створив host-пакет', False);

    DeleteFile(SourceDir + PathDelim + 'kernel.pas');
    RemoveDir(SourceDir);
    RemoveDir(OutputDir);
    RemoveDir(WorkDir);
  end;

  if Failures > 0 then
  begin
    WriteLn(StdErr, 'bazar-kistochka-build-selftest: FAIL, ', Failures,
      ' of ', Checks);
    Halt(1);
  end;
  WriteLn('bazar-kistochka-build-selftest: PASS, ', Checks, ' checks');
end.
