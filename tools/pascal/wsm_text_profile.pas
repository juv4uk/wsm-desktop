{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Профіль текстового подання ÷ишні: єдине джерело машинних ID.

  ÷казівка власника (#2506): типове й єдине внутрішнє подання тексту -
  стандартний KOI8-U (RFC 2319, Windows CP21866, IANA MIBenum 2088).
  UTF-8 лишається тільки на зовнішніх межах, де його вимагає формат або
  протокол, і завжди через явний адаптер.

  Цей модуль навмисно НЕ містить кодових таблиць: таблиця KOI8-U живе в
  одному місці (koi8_u.pas, #2507), а тут лише ідентифікатори профілів і
  точний розбір ID. Так не буває двох правд про те, що таке "koi8-u".

  Без динамічної пам'яті, без рядкових типів FPC і без SysUtils: модуль
  мусить збиратися і для хоста, і для вільностоящого ядра.
}
unit wsm_text_profile;

{$mode objfpc}{$H-}{$J-}{$IFDEF WSM_CODEPAGE_KOI8U}{$CODEPAGE 21866}{$ENDIF}

interface

type
  { Порядок значень стабільний: він потрапляє в конфігурацію й у знімки
    стану, тож нові профілі додаються лише в кінець. }
  TTextProfile = (
    tpKoi8U,     { внутрішнє подання системи: RFC 2319, CP21866 }
    tpAscii,     { 7-бітна проєкція для діагностики й вузьких каналів }
    tpApchxi,    { координатний простір клавіатури, не кодова сторінка }
    tpUtf8       { лише зовнішня межа: файли, протоколи, обмін }
  );

const
  { Машинні ID: стабільні, у нижньому регістрі, без пробілів. }
  WSM_TEXT_PROFILE_KOI8U = 'koi8-u';
  WSM_TEXT_PROFILE_ASCII = 'ascii';
  WSM_TEXT_PROFILE_APCHXI = 'apchxi';
  WSM_TEXT_PROFILE_UTF8 = 'utf-8';

  { Зовнішні імена для людей і для файлів, що вимагають офіційної назви. }
  WSM_TEXT_PROFILE_KOI8U_NAME = 'KOI8-U';
  WSM_TEXT_PROFILE_UTF8_NAME = 'UTF-8';

  { Номери, якими профіль називають ззовні. 0 означає "не кодова сторінка". }
  WSM_TEXT_PROFILE_KOI8U_CODEPAGE = 21866;
  WSM_TEXT_PROFILE_KOI8U_MIBENUM = 2088;
  WSM_TEXT_PROFILE_ASCII_CODEPAGE = 20127;
  WSM_TEXT_PROFILE_ASCII_MIBENUM = 3;
  WSM_TEXT_PROFILE_UTF8_CODEPAGE = 65001;
  WSM_TEXT_PROFILE_UTF8_MIBENUM = 106;

  WSM_TEXT_PROFILE_COUNT = 4;

  { Типове подання системи. Одне значення на весь код: міняти тут, а не
    в кожному модулі. }
  WSM_TEXT_PROFILE_DEFAULT = tpKoi8U;

{ Машинний ID профілю. Ніколи не nil. }
function TextProfileId(Profile: TTextProfile): PAnsiChar;

{ Офіційна назва профілю. Ніколи не nil. }
function TextProfileName(Profile: TTextProfile): PAnsiChar;

{ Кодова сторінка (Windows CP) або 0, якщо профіль не є кодовою сторінкою. }
function TextProfileCodepage(Profile: TTextProfile): LongInt;

{ IANA MIBenum або 0, якщо профіль не зареєстрований в IANA. }
function TextProfileMibEnum(Profile: TTextProfile): LongInt;

{ Чи можна цим профілем подавати текст усередині системи. Істина лише для
  KOI8-U: усе інше - або проєкція, або зовнішня межа. }
function TextProfileIsInternal(Profile: TTextProfile): Boolean;

{ Чи профіль існує лише на межі із зовнішнім світом. }
function TextProfileIsBoundary(Profile: TTextProfile): Boolean;

{ Точний розбір машинного ID. Порожній або невідомий ID - False, без
  мовчазної підміни на типовий профіль: підміна тут означала б тихо
  прочитати чужі байти як свої. Регістр не збігається з точним ID - False. }
function TextProfileParse(Id: PAnsiChar; IdLength: LongInt;
  out Profile: TTextProfile): Boolean;

implementation

const
  { Таблиця ID в тому самому порядку, що й TTextProfile. Тримається
    поруч із переліком, щоб додавання профілю не забуло жодного поля. }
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
  { Лівий рядок мусить скінчитися рівно там, де скінчився правий. }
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
