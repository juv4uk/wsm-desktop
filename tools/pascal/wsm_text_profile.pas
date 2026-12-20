{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Проф╕ль текстового подання Вишн╕: ╓дине джерело машинних ID.

  Вказ╕вка власника (#2506): типове й ╓дине внутр╕шн╓ подання тексту -
  стандартний KOI8-U (RFC 2319, Windows CP21866, IANA MIBenum 2088).
  UTF-8 лиша╓ться т╕льки на зовн╕шн╕х межах, де його вимага╓ формат або
  протокол, ╕ завжди через явний адаптер.

  Цей модуль навмисно НЕ м╕стить кодових таблиць: таблиця KOI8-U живе в
  одному м╕сц╕ (koi8_u.pas, #2507), а тут лише ╕дентиф╕катори проф╕л╕в ╕
  точний розб╕р ID. Так не бува╓ двох правд про те, що таке "koi8-u".

  Без динам╕чно╖ пам'ят╕, без рядкових тип╕в FPC ╕ без SysUtils: модуль
  мусить збиратися ╕ для хоста, ╕ для в╕льностоящого ядра.
}
unit wsm_text_profile;

{$mode objfpc}{$H-}{$J-}{$IFDEF WSM_CODEPAGE_KOI8U}{$codepage KOI8-U}{$ENDIF}

interface

type
  { Порядок значень стаб╕льний: в╕н потрапля╓ в конф╕гурац╕ю й у зн╕мки
    стану, тож нов╕ проф╕л╕ додаються лише в к╕нець. }
  TTextProfile = (
    tpKoi8U,     { внутр╕шн╓ подання системи: RFC 2319, CP21866 }
    tpAscii,     { 7-б╕тна про╓кц╕я для д╕агностики й вузьких канал╕в }
    tpApchxi,    { координатний прост╕р клав╕атури, не кодова стор╕нка }
    tpUtf8       { лише зовн╕шня межа: файли, протоколи, обм╕н }
  );

const
  { Машинн╕ ID: стаб╕льн╕, у нижньому рег╕стр╕, без проб╕л╕в. }
  WSM_TEXT_PROFILE_KOI8U = 'koi8-u';
  WSM_TEXT_PROFILE_ASCII = 'ascii';
  WSM_TEXT_PROFILE_APCHXI = 'apchxi';
  WSM_TEXT_PROFILE_UTF8 = 'utf-8';

  { Зовн╕шн╕ ╕мена для людей ╕ для файл╕в, що вимагають оф╕ц╕йно╖ назви. }
  WSM_TEXT_PROFILE_KOI8U_NAME = 'KOI8-U';
  WSM_TEXT_PROFILE_UTF8_NAME = 'UTF-8';

  { Номери, якими проф╕ль називають ззовн╕. 0 означа╓ "не кодова стор╕нка". }
  WSM_TEXT_PROFILE_KOI8U_CODEPAGE = 21866;
  WSM_TEXT_PROFILE_KOI8U_MIBENUM = 2088;
  WSM_TEXT_PROFILE_ASCII_CODEPAGE = 20127;
  WSM_TEXT_PROFILE_ASCII_MIBENUM = 3;
  WSM_TEXT_PROFILE_UTF8_CODEPAGE = 65001;
  WSM_TEXT_PROFILE_UTF8_MIBENUM = 106;

  WSM_TEXT_PROFILE_COUNT = 4;

  { Типове подання системи. Одне значення на весь код: м╕няти тут, а не
    в кожному модул╕. }
  WSM_TEXT_PROFILE_DEFAULT = tpKoi8U;

{ Машинний ID проф╕лю. Н╕коли не nil. }
function TextProfileId(Profile: TTextProfile): PAnsiChar;

{ Оф╕ц╕йна назва проф╕лю. Н╕коли не nil. }
function TextProfileName(Profile: TTextProfile): PAnsiChar;

{ Кодова стор╕нка (Windows CP) або 0, якщо проф╕ль не ╓ кодовою стор╕нкою. }
function TextProfileCodepage(Profile: TTextProfile): LongInt;

{ IANA MIBenum або 0, якщо проф╕ль не заре╓стрований в IANA. }
function TextProfileMibEnum(Profile: TTextProfile): LongInt;

{ Чи можна цим проф╕лем подавати текст усередин╕ системи. ╤стина лише для
  KOI8-U: усе ╕нше - або про╓кц╕я, або зовн╕шня межа. }
function TextProfileIsInternal(Profile: TTextProfile): Boolean;

{ Чи проф╕ль ╕сну╓ лише на меж╕ ╕з зовн╕шн╕м св╕том. }
function TextProfileIsBoundary(Profile: TTextProfile): Boolean;

{ Точний розб╕р машинного ID. Порожн╕й або нев╕домий ID - False, без
  мовчазно╖ п╕дм╕ни на типовий проф╕ль: п╕дм╕на тут означала б тихо
  прочитати чуж╕ байти як сво╖. Рег╕стр не зб╕га╓ться з точним ID - False. }
function TextProfileParse(Id: PAnsiChar; IdLength: LongInt;
  out Profile: TTextProfile): Boolean;

implementation

const
  { Таблиця ID в тому самому порядку, що й TTextProfile. Трима╓ться
    поруч ╕з перел╕ком, щоб додавання проф╕лю не забуло жодного поля. }
  ProfileIds: array[TTextProfile] of PAnsiChar = (
    WSM_TEXT_PROFILE_KOI8U,
    WSM_TEXT_PROFILE_ASCII,
    WSM_TEXT_PROFILE_APCHXI,
    WSM_TEXT_PROFILE_UTF8
  );
  ProfileNames: array[TTextProfile] of PAnsiChar = (
    WSM_TEXT_PROFILE_KOI8U_NAME,
    'ASCII',
    'APCHXI',
    WSM_TEXT_PROFILE_UTF8_NAME
  );
  ProfileCodepages: array[TTextProfile] of LongInt = (
    WSM_TEXT_PROFILE_KOI8U_CODEPAGE,
    WSM_TEXT_PROFILE_ASCII_CODEPAGE,
    0,
    WSM_TEXT_PROFILE_UTF8_CODEPAGE
  );
  ProfileMibEnums: array[TTextProfile] of LongInt = (
    WSM_TEXT_PROFILE_KOI8U_MIBENUM,
    WSM_TEXT_PROFILE_ASCII_MIBENUM,
    0,
    WSM_TEXT_PROFILE_UTF8_MIBENUM
  );

function SameBytes(Left: PAnsiChar; LeftLength: LongInt; Right: PAnsiChar): Boolean;
var
  I: LongInt;
begin
  SameBytes := False;
  if (Left = nil) or (Right = nil) or (LeftLength <= 0) then
    Exit;
  I := 0;
  while I < LeftLength do
  begin
    if (Right[I] = #0) or (Left[I] <> Right[I]) then
      Exit;
    Inc(I);
  end;
  { Л╕вий рядок мусить ск╕нчитися р╕вно там, де ск╕нчився правий. }
  SameBytes := Right[LeftLength] = #0;
end;

function TextProfileId(Profile: TTextProfile): PAnsiChar;
begin
  TextProfileId := ProfileIds[Profile];
end;

function TextProfileName(Profile: TTextProfile): PAnsiChar;
begin
  TextProfileName := ProfileNames[Profile];
end;

function TextProfileCodepage(Profile: TTextProfile): LongInt;
begin
  TextProfileCodepage := ProfileCodepages[Profile];
end;

function TextProfileMibEnum(Profile: TTextProfile): LongInt;
begin
  TextProfileMibEnum := ProfileMibEnums[Profile];
end;

function TextProfileIsInternal(Profile: TTextProfile): Boolean;
begin
  TextProfileIsInternal := Profile = tpKoi8U;
end;

function TextProfileIsBoundary(Profile: TTextProfile): Boolean;
begin
  TextProfileIsBoundary := Profile = tpUtf8;
end;

function TextProfileParse(Id: PAnsiChar; IdLength: LongInt;
  out Profile: TTextProfile): Boolean;
var
  Candidate: TTextProfile;
begin
  Profile := WSM_TEXT_PROFILE_DEFAULT;
  TextProfileParse := False;
  if (Id = nil) or (IdLength <= 0) then
    Exit;
  for Candidate := Low(TTextProfile) to High(TTextProfile) do
    if SameBytes(Id, IdLength, ProfileIds[Candidate]) then
    begin
      Profile := Candidate;
      TextProfileParse := True;
      Exit;
    end;
end;

end.
