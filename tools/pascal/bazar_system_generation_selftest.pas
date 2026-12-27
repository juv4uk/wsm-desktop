{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Самотест поколінь системи Bazar: збереження, перемикання, відкат. }
{$mode fpc}{$H+}{$CODEPAGE UTF8}
program bazar_system_generation_selftest;

uses
  SysUtils, bazar_system_generation;

var
  Checks, Failures: LongInt;
  Base, Dir, ErrorText, ManifestText: string;
  Gen, Prev: QWord;
  HasPrev: Boolean;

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

function Manifest1: string;
begin
  Manifest1 := 'manifest=1' + #10 + 'source=bazar-cache' + #10 +
    'generation=1' + #10 + 'previous=none' + #10 + 'package.count=1' + #10 +
    'package.1=bazar-0.1.0-1f7f00f' + #10;
end;

function Manifest2: string;
begin
  Manifest2 := 'manifest=1' + #10 + 'source=bazar-cache' + #10 +
    'generation=2' + #10 + 'previous=1' + #10 + 'package.count=1' + #10 +
    'package.1=bazar-0.1.0-1f7f00f' + #10;
end;

procedure Cleanup;
begin
  DeleteFile(Dir + '/current');
  DeleteFile(Dir + '/current.tmp');
  DeleteFile(Dir + '/generations/1');
  DeleteFile(Dir + '/generations/2');
  RemoveDir(Dir + '/generations');
  RemoveDir(Dir);
end;

begin
  Checks := 0;
  Failures := 0;
  Base := GetTempDir;
  Dir := Base + 'bazar-system-generation-selftest-' +
    IntToStr(Int64(GetProcessID));
  Cleanup;

  { Покоління 0 - відмова; перше збереження - успіх. }
  Check('покоління 0 відхиляється',
    not BazarSystemGenerationSave(Dir, Manifest1, 0, ErrorText));
  Check('покоління 1 зберігається',
    BazarSystemGenerationSave(Dir, Manifest1, 1, ErrorText));
  Check('покоління 1 не перезаписується',
    not BazarSystemGenerationSave(Dir, Manifest1, 1, ErrorText));
  Check('маніфест з іншим номером відхиляється',
    not BazarSystemGenerationSave(Dir, Manifest1, 2, ErrorText));
  Check('маніфест без generation= відхиляється',
    not BazarSystemGenerationSave(Dir, 'manifest=1' + #10 + 'previous=none' +
      #10, 3, ErrorText));

  { До перемикання активного покоління немає. }
  Check('активного покоління спершу немає',
    not BazarSystemGenerationCurrent(Dir, Gen, ManifestText, ErrorText));

  { Перемикання на існуюче й на неіснуюче. }
  Check('перемикання на 1',
    BazarSystemGenerationSwitch(Dir, 1, ErrorText));
  Check('current = 1 і маніфест той самий',
    BazarSystemGenerationCurrent(Dir, Gen, ManifestText, ErrorText) and
    (Gen = 1) and (ManifestText = Manifest1));
  Check('перемикання на неіснуюче 99 відхиляється',
    not BazarSystemGenerationSwitch(Dir, 99, ErrorText));
  Check('покоління 1 перше: відкотитись нема куди',
    not BazarSystemGenerationRollback(Dir, Gen, ErrorText));

  { Друге покоління з previous=1 і відкат на нього. }
  Check('покоління 2 зберігається',
    BazarSystemGenerationSave(Dir, Manifest2, 2, ErrorText));
  Check('перемикання на 2',
    BazarSystemGenerationSwitch(Dir, 2, ErrorText));
  Check('current = 2',
    BazarSystemGenerationCurrent(Dir, Gen, ManifestText, ErrorText) and
    (Gen = 2));
  Check('відкат веде на 1',
    BazarSystemGenerationRollback(Dir, Gen, ErrorText) and (Gen = 1));
  Check('після відкату current = 1',
    BazarSystemGenerationCurrent(Dir, Gen, ManifestText, ErrorText) and
    (Gen = 1));
  Check('читання покоління 2',
    BazarSystemGenerationRead(Dir, 2, ManifestText, ErrorText) and
    (ManifestText = Manifest2));
  Check('читання неіснуючого 7 відхиляється',
    not BazarSystemGenerationRead(Dir, 7, ManifestText, ErrorText));

  { Рядок previous= розбирається окремо. }
  Check('previous=none дає HasPrevious=False',
    BazarSystemManifestPrevious(Manifest1, Prev, HasPrev, ErrorText) and
    (not HasPrev) and (Prev = 0));
  Check('previous=1 дає HasPrevious=True',
    BazarSystemManifestPrevious(Manifest2, Prev, HasPrev, ErrorText) and
    HasPrev and (Prev = 1));
  Check('маніфест без previous= відхиляється',
    not BazarSystemManifestPrevious('manifest=1' + #10 + 'generation=1' + #10,
      Prev, HasPrev, ErrorText));

  Cleanup;
  if Failures > 0 then
  begin
    WriteLn(StdErr, 'bazar-system-generation-selftest: FAIL, ', Failures,
      ' of ', Checks);
    Halt(1);
  end;
  WriteLn('bazar-system-generation-selftest: PASS, ', Checks, ' checks');
end.
