{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 AHAPXICT }
{
  Самотест межі «картка пакета -> хост WASI» (#2834).

  Перевіряється саме те, чого не було: програма дістає файли й годинник
  тільки тоді, коли це дозволила картка. Негативні випадки важливіші за
  позитивний: мовчазна згода тут була б дірою.
}
{$mode fpc}{$H+}{$CODEPAGE UTF8}
program vy_wasi_rights_selftest;

uses
  {$IFDEF UNIX}cwstring,{$ENDIF}
  SysUtils, vy_card, vy_wasi;

var
  Checks, Failures: LongInt;

procedure Check(const Name: string; Ok: Boolean);
begin
  Inc(Checks);
  if Ok then
    WriteLn('ok   ', Name)
  else
  begin
    Inc(Failures);
    WriteLn('FAIL ', Name);
  end;
end;

function CardWithFiles(const Value: string): TCard;
begin
  CardWithFiles := Default(TCard);
  CardWithFiles.Rights[crScreen] := 'own-window';
  CardWithFiles.Rights[crKeyboard] := 'when-focused';
  CardWithFiles.Rights[crClock] := 'none';
  CardWithFiles.Rights[crFiles] := Value;
  CardWithFiles.Rights[crNet] := 'none';
end;

function ResolvesPathOpen(const H: TWasiHost): Boolean;
begin
  ResolvesPathOpen := WasiResolve(@H, 'wasi_snapshot_preview1', 'path_open') >= 0;
end;

const
  CardText =
    'card=1'#10 +
    'id=hodynnyk'#10 +
    'version=1.0'#10 +
    'title=Годинник'#10 +
    'licence=LicenseRef-VOLNOSTI'#10 +
    'system=0.1'#10 +
    'icon=icon.txt'#10 +
    'window.1.title=Годинник'#10 +
    'window.1.size=120x120'#10 +
    'window.1.resize=no'#10 +
    'window.1.desk-icon=yes'#10 +
    'opens='#10 +
    'rights.screen=own-window'#10 +
    'rights.keyboard=when-focused'#10 +
    'rights.clock=read'#10 +
    'rights.files=none'#10 +
    'rights.net=none'#10;

procedure TestNoCard;
var
  H: TWasiHost;
begin
  H := Default(TWasiHost);
  Check('без картки файли не дозволені', not WasiHostAllows(H, crFiles));
  Check('без картки годинник не дозволений', not WasiHostAllows(H, crClock));
  Check('без картки path_open не резолвиться', not ResolvesPathOpen(H));
end;

procedure TestFilesNone;
var
  H: TWasiHost;
  Card: TCard;
begin
  H := Default(TWasiHost);
  Card := CardWithFiles('none');
  Check('files=none не видає теку', not WasiHostApplyCard(H, Card, '/tmp'));
  Check('files=none каже причину кодом', Pos('files=none', H.Refusal) = 1);
  Check('files=none не відкриває path_open', not ResolvesPathOpen(H));
end;

procedure TestFilesAsk;
var
  H: TWasiHost;
  Card: TCard;
begin
  H := Default(TWasiHost);
  Card := CardWithFiles('ask');
  Check('files=ask не видає теку сам', not WasiHostApplyCard(H, Card, '/tmp'));
  Check('files=ask каже причину кодом', Pos('files=ask', H.Refusal) = 1);
  Check('files=ask не відкриває path_open', not ResolvesPathOpen(H));
end;

procedure TestFilesOwnFolder;
var
  H: TWasiHost;
  Card: TCard;
  Dir: string;
begin
  H := Default(TWasiHost);
  Dir := IncludeTrailingPathDelimiter(GetTempDir) + 'wsm-wasi-rights-' + IntToStr(GetProcessID);
  ForceDirectories(Dir);
  Card := CardWithFiles('own-folder');
  Check('files=own-folder видає теку пакета', WasiHostApplyCard(H, Card, Dir));
  Check('files=own-folder відкриває path_open', ResolvesPathOpen(H));
  Check('видана тека не породжує відмови', H.Refusal = '');
  RemoveDir(Dir);
end;

procedure TestMissingFolder;
var
  H: TWasiHost;
  Card: TCard;
begin
  H := Default(TWasiHost);
  Card := CardWithFiles('own-folder');
  Check('тека, якої немає, не видається',
    not WasiHostApplyCard(H, Card, '/nonexistent-wsm-package-dir'));
  Check('відсутня тека каже причину кодом', Pos('files=missing-dir', H.Refusal) = 1);
  Check('відсутня тека не відкриває path_open', not ResolvesPathOpen(H));
end;

procedure TestClockRights;
var
  H: TWasiHost;
  Card: TCard;
begin
  H := Default(TWasiHost);
  Card := CardWithFiles('none');
  Card.Rights[crClock] := 'none';
  WasiHostApplyCard(H, Card, '/tmp');
  Check('clock=none не дозволяє годинник', not WasiHostAllows(H, crClock));

  H := Default(TWasiHost);
  Card.Rights[crClock] := 'read';
  WasiHostApplyCard(H, Card, '/tmp');
  Check('clock=read дозволяє годинник', WasiHostAllows(H, crClock));
end;

procedure TestCardFromText;
var
  H: TWasiHost;
  Card: TCard;
  Err: string;
  WithCard: TWasiHost;
begin
  H := Default(TWasiHost);
  Check('картка з тексту розбирається', CardParse(CardText, Card, Err));
  WithCard := Default(TWasiHost);
  WithCard.Card := Card;
  WithCard.HasCard := True;
  Check('розібрана картка керує годинником', WasiHostAllows(WithCard, crClock));
  Check('розібрана картка не дає файлів',
    not WasiHostApplyCard(H, Card, '/tmp'));
  Check('розібрана картка з files=none каже причину кодом',
    Pos('files=none', H.Refusal) = 1);
end;

begin
  TestNoCard;
  TestFilesNone;
  TestFilesAsk;
  TestFilesOwnFolder;
  TestMissingFolder;
  TestClockRights;
  TestCardFromText;

  WriteLn('Перевірок: ', Checks, '; помилок: ', Failures);
  if Failures <> 0 then
    Halt(1);
  WriteLn('VY_WASI_RIGHTS_SELFTEST_OK');
end.
