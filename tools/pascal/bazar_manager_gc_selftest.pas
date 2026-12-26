{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Self-test for Bazar's deliberately non-destructive GC preview. }
program bazar_manager_gc_selftest;

{$mode fpc}{$modeswitch out}{$modeswitch result}{$H+}{$CODEPAGE UTF8}

uses
  SysUtils, BaseUnix, bazar_manager, cwstring, wsm_utf8_locale;

var
  Checks, Failures: LongInt;
  StoreRoot, LinkRoot, Report, ErrorText: string;
  GcResult, LinkCreated: Boolean;
  LinkStatus: cint;

procedure Check(const Name: string; Ok: Boolean);
begin
  Inc(Checks);
  if Ok then
    WriteLn('  PASS  ', Name)
  else
  begin
    Inc(Failures);
    WriteLn('  FAIL  ', Name);
  end;
end;

begin
  Checks := 0;
  Failures := 0;
  LinkCreated := False;
  StoreRoot := IncludeTrailingPathDelimiter(GetTempDir) +
    'bazar-gc-preview-selftest-' + IntToStr(fpGetPid);
  LinkRoot := StoreRoot + '-link';

  if not CreateDir(StoreRoot) then
  begin
    WriteLn(StdErr, 'FAIL: cannot reserve the private GC self-test directory: ', StoreRoot);
    Halt(2);
  end;

  { У FPC mode немає try..finally (#3417): прибирання в кінці тіла. }
  begin
    { A valid root is reported, but GC remains disabled and read-only. }
    GcResult := BazarManagerGcPreview(StoreRoot, Report, ErrorText);
    Check('valid store root remains a non-destructive dry-run',
      (not GcResult) and (ErrorText = '') and
      (Pos('Автоматичний GC заблоковано', Report) = 1));
    Check('valid dry-run reports the normalized store root',
      Pos('Корінь: ' + IncludeTrailingPathDelimiter(StoreRoot), Report) > 0);
    Check('valid dry-run reports that no candidate or file was changed',
      (Pos('Жоден пакет не позначено кандидатом', Report) > 0) and
      (Pos('файл не змінено', Report) > 0));

    { Empty roots must not be presented as a normal preview. }
    GcResult := BazarManagerGcPreview('', Report, ErrorText);
    Check('empty store root is rejected',
      (not GcResult) and (ErrorText <> '') and
      (Pos('GC не виконано', Report) = 1));

    { A symlink root is not a second spelling of the same store. }
    LinkStatus := fpSymlink(PChar(StoreRoot), PChar(LinkRoot));
    LinkCreated := LinkStatus = 0;
    Check('symlink fixture was created', LinkCreated);
    if LinkCreated then
    begin
      GcResult := BazarManagerGcPreview(LinkRoot, Report, ErrorText);
      Check('symlink store root is rejected by dry-run',
        (not GcResult) and (ErrorText <> '') and
        (Pos('не може бути символьним посиланням', ErrorText) > 0));
      Check('rejected symlink preview does not remove the real store',
        DirectoryExists(StoreRoot));
    end;

    Check('the real store remains present after every preview',
      DirectoryExists(StoreRoot));
  end;
  if LinkCreated then
    fpUnlink(PChar(LinkRoot));
  RemoveDir(StoreRoot);

  WriteLn;
  WriteLn('Bazar GC preview: ', Checks, ' checks, ', Failures, ' failures');
  if Failures > 0 then
    Halt(1);
end.
