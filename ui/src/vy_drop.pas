{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Що можна кинути на що.

  Пряма ман╕пуляц╕я без приховано╖ маг╕╖: якщо кидок неможливий -
  ╕нтерфейс не да╓ його зробити взагал╕, а не пов╕домля╓ про помилку
  п╕сля. Тому р╕шення ухвалю╓ться ДО д╕╖, чистою функц╕╓ю над двома
  видами об'╓кт╕в.

  Три в╕дпов╕д╕, не дв╕:
    dvAllow         - можна, без питань;
    dvNeedsConfirm  - можна, але з явним п╕дтвердженням (руйн╕вне);
    dvDeny          - не можна, ╕ крапка.

  Двох в╕дпов╕дей мало: "видалити пакет" ╕ "встановити пакет" - обидва
  дозволен╕, але одне з них незворотне. }

unit vy_drop;

{$mode objfpc}{$H+}{$codepage utf8}

interface

type
  TObjectKind = (okFile, okFolder, okPackage, okProgram, okDevice,
                 okDisk, okTrash);

  TDropVerdict = (dvAllow, dvNeedsConfirm, dvDeny);

{ Р╕шення про кидок. Н╕коли не кида╓ винятк╕в ╕ не ма╓ стану. }
function DropVerdict(Source, Target: TObjectKind): TDropVerdict;

{ Коротке пояснення зрозум╕лою мовою - для п╕дказки п╕д курсором. }
function DropReason(Source, Target: TObjectKind): string;

{ Р╕шення з урахуванням обставин: ╕дея з Lisa - ц╕ль п╕дсв╕чу╓ться лише
  тод╕, коли кидок справд╕ можливий, а не лише коли в╕н можливий за видами.
  Перев╕рки йдуть в╕д найважлив╕шо╖: спершу "чому н╕", ╕ лише тод╕ вид. }
type
  TDropWhy = (
    dwOk,              { причин в╕дмовляти нема }
    dwKindDenied,      { цей вид на цей вид не кладуть }
    dwIntoSelf,        { тека сама в себе чи у свого нащадка: петля }
    dwDiskWithOthers,  { диск разом ╕з чимось ╕ншим }
    dwTargetBusy,      { ц╕ль зараз коп╕ю╓ться або переноситься }
    dwNoSpace          { на ц╕л╕ браку╓ м╕сця }
  );

  TDropContext = record
    SourceCount: LongInt;      { ск╕льки предмет╕в кидають разом }
    HasDisk: Boolean;          { серед них ╓ диск }
    IntoSelfOrDescendant: Boolean;
    TargetBusy: Boolean;
    NeededBlocks: Int64;       { ск╕льки м╕сця потр╕бно; 0 якщо нев╕домо }
    FreeBlocks: Int64;         { ск╕льки в╕льно; береться до уваги лише при Needed > 0 }
  end;

{ Контекст для одного предмета: усе нейтральне. }
procedure DropContextInit(out Context: TDropContext);

{ Чому кидок неможливий (dwOk - можливий). }
function DropWhy(Source, Target: TObjectKind;
  const Context: TDropContext): TDropWhy;

{ П╕дсумкове р╕шення: те, що й DropVerdict, але dvDeny при будь-як╕й причин╕. }
function DropVerdictIn(Source, Target: TObjectKind;
  const Context: TDropContext): TDropVerdict;

{ Назва виду об'╓кта - для показу й для тест╕в. }
function ObjectKindName(K: TObjectKind): string;

implementation

function ObjectKindName(K: TObjectKind): string;
begin
  case K of
    okFile: Result := #$C6#$C1#$CA#$CC'';
    okFolder: Result := #$D4#$C5#$CB#$C1'';
    okPackage: Result := #$D0#$C1#$CB#$C5#$D4'';
    okProgram: Result := #$D0#$D2#$CF#$C7#$D2#$C1#$CD#$C1'';
    okDevice: Result := #$D0#$D2#$C9#$D3#$D4#$D2#$A6#$CA'';
    okDisk: Result := #$C4#$C9#$D3#$CB'';
    okTrash: Result := #$CB#$CF#$DB#$C9#$CB'';
  else
    { Нев╕домий вид не маску╓мо порожн╕м рядком: п╕дказка п╕д курсором
      мусить чесно сказати, що об'╓кт нев╕домий. }
    Result := #$CE#$C5#$D7#$A6#$C4#$CF#$CD#$C9#$CA' '#$CF#$C2''''#$A4#$CB#$D4'';
  end;
end;

function DropVerdict(Source, Target: TObjectKind): TDropVerdict;
begin
  { Кошик: прийма╓ файли, теки, пакети, програми. Пристро╖ й диски -
    н╕коли: викинути зал╕зо в кошик не ма╓ сенсу, ╕ краще, щоб
    ╕нтерфейс цього не дозволяв, н╕ж пояснював. }
  if Target = okTrash then
  begin
    case Source of
      okFile, okFolder, okPackage, okProgram: Exit(dvNeedsConfirm);
      else Exit(dvDeny);
    end;
  end;

  { Диск прийма╓ пакет (встановити) ╕ файли (покласти). Пристр╕й на
    диск не кладуть. }
  if Target = okDisk then
  begin
    case Source of
      okPackage, okFile, okFolder: Exit(dvAllow);
      else Exit(dvDeny);
    end;
  end;

  { Програма в╕дкрива╓ файл або теку. Пакет на програму - н╕. }
  if Target = okProgram then
  begin
    case Source of
      okFile, okFolder: Exit(dvAllow);
      else Exit(dvDeny);
    end;
  end;

  { Тека прийма╓ файли й теки. }
  if Target = okFolder then
  begin
    case Source of
      okFile, okFolder: Exit(dvAllow);
      else Exit(dvDeny);
    end;
  end;

  { На пристр╕й не кидають н╕чого: зал╕зо не прийма╓ вм╕ст. }
  if Target = okDevice then Exit(dvDeny);

  { Файл, пакет, програма як ц╕ль - не приймають н╕чого. }
  Result := dvDeny;
end;

procedure DropContextInit(out Context: TDropContext);
begin
  Context.SourceCount := 1;
  Context.HasDisk := False;
  Context.IntoSelfOrDescendant := False;
  Context.TargetBusy := False;
  Context.NeededBlocks := 0;
  Context.FreeBlocks := 0;
end;

function DropWhy(Source, Target: TObjectKind;
  const Context: TDropContext): TDropWhy;
begin
  if DropVerdict(Source, Target) = dvDeny then
    Exit(dwKindDenied);
  if Context.IntoSelfOrDescendant then
    Exit(dwIntoSelf);
  if (Context.SourceCount > 1) and (Context.HasDisk or (Source = okDisk)) then
    Exit(dwDiskWithOthers);
  if Context.TargetBusy then
    Exit(dwTargetBusy);
  { У кошик "м╕сце" не потр╕бне: це в╕дкладене видалення. }
  if (Target <> okTrash) and (Context.NeededBlocks > 0) and
     (Context.NeededBlocks > Context.FreeBlocks) then
    Exit(dwNoSpace);
  Result := dwOk;
end;

function DropVerdictIn(Source, Target: TObjectKind;
  const Context: TDropContext): TDropVerdict;
begin
  if DropWhy(Source, Target, Context) <> dwOk then
    Exit(dvDeny);
  Result := DropVerdict(Source, Target);
end;

function DropReason(Source, Target: TObjectKind): string;
begin
  case DropVerdict(Source, Target) of
    dvAllow:
      begin
        if (Target = okDisk) and (Source = okPackage) then
          Result := #$D7#$D3#$D4#$C1#$CE#$CF#$D7#$C9#$D4#$C9' '#$D0#$C1#$CB#$C5#$D4' '#$CE#$C1' '#$C4#$C9#$D3#$CB''
        else if (Target = okProgram) and (Source = okFile) then
          Result := #$D7#$A6#$C4#$CB#$D2#$C9#$D4#$C9' '#$C6#$C1#$CA#$CC' '#$D0#$D2#$CF#$C7#$D2#$C1#$CD#$CF#$C0''
        else
          Result := UTF8String(#$D0#$CF#$CB#$CC#$C1#$D3#$D4#$C9' ') + ObjectKindName(Source) +
            UTF8String(' '#$D5' ') + ObjectKindName(Target);
      end;
    dvNeedsConfirm:
      Result := UTF8String(#$D7#$C9#$C4#$C1#$CC#$C9#$D4#$C9' ') + ObjectKindName(Source) +
        UTF8String(' - '#$C3#$C5' '#$CE#$C5#$DA#$D7#$CF#$D2#$CF#$D4#$CE#$CF'');
    dvDeny:
      Result := ObjectKindName(Source) + UTF8String(' '#$CE#$C5' '#$CD#$CF#$D6#$CE#$C1' '#$D0#$CF#$CB#$CC#$C1#$D3#$D4#$C9' '#$CE#$C1' ') +
        ObjectKindName(Target);
  end;
end;

end.
