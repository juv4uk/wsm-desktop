{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Самотест проф╕лю текстового подання: машинн╕ ID, номери CP/MIBenum,
  правило "всередин╕ системи лише KOI8-U", точний розб╕р без мовчазного
  в╕дкату на типовий проф╕ль.
}
program wsm_text_profile_selftest;

{$mode objfpc}{$H-}{$J-}{$IFDEF WSM_CODEPAGE_KOI8U}{$codepage KOI8-U}{$ENDIF}

uses
  wsm_text_profile;

var
  Failures: LongInt;
  P: TTextProfile;

procedure Check(const Name: ShortString; Ok: Boolean);
begin
  if Ok then
    WriteLn('PASS: ', Name)
  else
  begin
    WriteLn('FAIL: ', Name);
    Inc(Failures);
  end;
end;

function IdOf(const S: AnsiString): Boolean;
begin
  IdOf := TextProfileParse(PAnsiChar(S), Length(S), P);
end;

begin
  Failures := 0;

  { Машинн╕ ID - р╕вно т╕, що записан╕ в контракт╕ #2506. }
  Check('id koi8-u', TextProfileId(tpKoi8U) = 'koi8-u');
  Check('id ascii', TextProfileId(tpAscii) = 'ascii');
  Check('id apchxi', TextProfileId(tpApchxi) = 'apchxi');
  Check('id utf-8', TextProfileId(tpUtf8) = 'utf-8');

  { Оф╕ц╕йна назва й номери стандарту. }
  Check('name KOI8-U', TextProfileName(tpKoi8U) = 'KOI8-U');
  Check('cp 21866', TextProfileCodepage(tpKoi8U) = 21866);
  Check('mib 2088', TextProfileMibEnum(tpKoi8U) = 2088);
  Check('utf-8 cp 65001', TextProfileCodepage(tpUtf8) = 65001);
  Check('utf-8 mib 106', TextProfileMibEnum(tpUtf8) = 106);
  Check('ascii cp 20127', TextProfileCodepage(tpAscii) = 20127);

  { Усередин╕ системи - лише KOI8-U; UTF-8 лише на меж╕; АПЧХ╤ не ╓
    кодовою стор╕нкою взагал╕. }
  Check('default is koi8-u', WSM_TEXT_PROFILE_DEFAULT = tpKoi8U);
  Check('koi8-u is internal', TextProfileIsInternal(tpKoi8U));
  Check('utf-8 is not internal', not TextProfileIsInternal(tpUtf8));
  Check('ascii is not internal', not TextProfileIsInternal(tpAscii));
  Check('utf-8 is boundary', TextProfileIsBoundary(tpUtf8));
  Check('koi8-u is not boundary', not TextProfileIsBoundary(tpKoi8U));
  Check('apchxi has no codepage', TextProfileCodepage(tpApchxi) = 0);
  Check('apchxi has no mibenum', TextProfileMibEnum(tpApchxi) = 0);

  { Точний розб╕р: кожен ID розбира╓ться у св╕й проф╕ль. }
  Check('parse koi8-u', IdOf('koi8-u') and (P = tpKoi8U));
  Check('parse ascii', IdOf('ascii') and (P = tpAscii));
  Check('parse apchxi', IdOf('apchxi') and (P = tpApchxi));
  Check('parse utf-8', IdOf('utf-8') and (P = tpUtf8));

  { Порожн╕й, нев╕домий, обр╕заний, довший ╕ з ╕ншим рег╕стром - в╕дмова,
    без п╕дм╕ни на типовий проф╕ль. }
  Check('reject empty', not IdOf(''));
  Check('reject unknown', not IdOf('koi8'));
  Check('reject koi8-kb', not IdOf('koi8-kb'));
  Check('reject koi8-ua', not IdOf('koi8-ua'));
  Check('reject uppercase', not IdOf('KOI8-U'));
  Check('reject trailing', not IdOf('koi8-u '));
  Check('reject prefix', not IdOf('koi8-u-x'));

  { Розб╕р за довжиною, а не за нулем: п╕дрядок усередин╕ довшого буфера. }
  Check('parse by length', TextProfileParse('koi8-u;x', 6, P) and (P = tpKoi8U));
  Check('reject by length', not TextProfileParse('koi8-u;x', 7, P));

  { П╕сля в╕дмови проф╕ль лиша╓ться типовим, а не "тим, що був ран╕ше". }
  P := tpUtf8;
  Check('reject resets to default', not IdOf('nope') and (P = tpKoi8U));

  if Failures <> 0 then
  begin
    WriteLn('FAIL: ', Failures, ' перев╕рок не пройдено');
    Halt(1);
  end;
  WriteLn('PASS: проф╕ль текстового подання узгоджений (KOI8-U типовий)');
end.
