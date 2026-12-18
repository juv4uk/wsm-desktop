{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Модель "чар╕вних л╕нз" - прозорих шар╕в, як╕ наводять на об'╓кт ╕
  показують його суть без меню й без терм╕налу.

  Це ЛИШЕ модель: яка л╕нза до якого об'╓кта й що вона показу╓. Н╕
  малювання, н╕ вводу тут нема╓ - щоб контракт можна було перев╕рити
  селфтестом, не п╕дн╕маючи ╕нтерфейс.

  Головне правило: л╕нза НЕ ЗМ╤НЮ╢ об'╓кт. Вона лише показу╓. Л╕нза,
  яка може зм╕нити, - це небезпечна кнопка п╕д виглядом скла.
}
{$mode objfpc}{$H-}
unit vy_lens;

interface

type
  { Що саме лежить п╕д л╕нзою. }
  TLensSubject = (
    lsNothing,     { порожн╓ м╕сце столу }
    lsPackage,     { пакет bazar }
    lsDevice,      { пристр╕й зал╕за }
    lsProgram,     { програма }
    lsDocument     { документ }
  );

  { Який шар показувати. }
  TLensKind = (
    lkNone,        { л╕нза не потр╕бна }
    lkTrust,       { р╕вень дов╕ри й причина }
    lkHardware,    { карта зал╕за }
    lkProgram      { що це за програма й чим вона ╓ }
  );

  { Обмежений рядок для значення л╕нзи. Окремий тип, бо FPC не
    дозволя╓ string[63] прямо в параметр╕ ("cannot contain local type
    definitions"), а тримати в п╕дмножин╕ необмежений string - марно
    витрачати бюджет. }
  TLensValue = string[63];

  TLensInfo = record
    Kind: TLensKind;
    Title: string[31];
    { Що л╕нза показу╓. Заповню╓ ТОЙ, ХТО ЗНА╢ ДАН╤: ╕нтерфейс не
      тягне юн╕т ╕нструмент╕в ╕ не зна╓, зв╕дки взято рядок. }
    Value: TLensValue;
    { Чи л╕нза лише чита╓. Завжди True - поле ╓, щоб це було видно
      в структур╕, а не т╕льки в коментар╕. }
    ReadOnly: Boolean;
  end;

{ Яка л╕нза до цього об'╓кта. }
function LensFor(Subject: TLensSubject): TLensKind;

{ Повний опис л╕нзи для об'╓кта. }
function LensInfo(Subject: TLensSubject): TLensInfo;

{ Чи л╕нза щось показу╓ взагал╕. }
function LensShows(Subject: TLensSubject): Boolean;

{ Опис л╕нзи з╕ значенням в╕д джерела даних.

  Межа навмисна: сюди приходить ГОТОВИЙ рядок, а не тип ╕з
  tools/pascal. ╤нтерфейс не ма╓ залежати в╕д ╕нструмент╕в - ╕накше
  "ядро й ╕нтерфейс одне ц╕ле" перетворю╓ться на тягар.

  Порожн╓ значення не ста╓ "все гаразд": л╕нза лиша╓ться без вм╕сту,
  ╕ це видно. }
function LensWithValue(Subject: TLensSubject;
  const Value: TLensValue): TLensInfo;

implementation

function LensFor(Subject: TLensSubject): TLensKind;
begin
  case Subject of
    lsPackage:  Result := lkTrust;
    lsDevice:   Result := lkHardware;
    lsProgram:  Result := lkProgram;
    { Документ показу╓ себе сам: вм╕ст ╕ ╓ його суть. }
    lsDocument: Result := lkNone;
    lsNothing:  Result := lkNone;
  else
    { Нев╕домий об'╓кт - не вгаду╓мо. }
    Result := lkNone;
  end;
end;

function LensInfo(Subject: TLensSubject): TLensInfo;
begin
  Result.Kind := LensFor(Subject);
  Result.ReadOnly := True;
  case Result.Kind of
    lkTrust:    Result.Title := #$C4#$CF#$D7#$A6#$D2#$C1'';
    lkHardware: Result.Title := #$DA#$C1#$CC#$A6#$DA#$CF'';
    lkProgram:  Result.Title := #$D0#$D2#$CF#$C7#$D2#$C1#$CD#$C1'';
  else
    Result.Title := '';
  end;
end;

function LensShows(Subject: TLensSubject): Boolean;
begin
  Result := LensFor(Subject) <> lkNone;
end;

function LensWithValue(Subject: TLensSubject;
  const Value: TLensValue): TLensInfo;
begin
  Result := LensInfo(Subject);
  Result.Value := Value;
end;

end.
