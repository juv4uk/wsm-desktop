{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Кожен результат перенесення має повну, однозначну коротку назву.
  Перевіряємо точний текст усіх елементів enum, не лише відсутність обрізання. }
program vy_transfer_name_selftest;

{$mode objfpc}{$H+}{$codepage utf8}

uses
  SysUtils, vy_transfer;

const
  ExpectedNames: array[TTransferResult] of string = (
    'виконано',
    'нічого переносити',
    'система лише для читання',
    'вихідного предмета нема',
    'цільового каталогу нема',
    'у цілі вже є предмет із таким іменем',
    'два предмети мають однакове ім''я',
    'каталог не можна покласти в себе',
    'бракує місця',
    'збій копіювання, зроблене прибрано',
    'збій копіювання, частину зробленого прибрати не вдалося',
    'перенесено, але частину джерел прибрати не вдалося'
  );

var
  Failures, Checks: LongInt;
  R: TTransferResult;
  Actual: TTransferResultText;

procedure Check(const Name: string; Passed: Boolean);
begin
  Inc(Checks);
  if Passed then
    WriteLn('  PASS  ', Name)
  else
  begin
    WriteLn('  FAIL  ', Name);
    Inc(Failures);
  end;
end;

begin
  if (ParamCount <> 1) or (ParamStr(1) <> '--selftest') then
  begin
    WriteLn('Використання: vy_transfer_name_selftest --selftest');
    Halt(2);
  end;

  Failures := 0;
  Checks := 0;
  Check('тип результату — 256-байтовий ShortString',
    SizeOf(TTransferResultText) = 256);

  for R := Low(TTransferResult) to High(TTransferResult) do
  begin
    Actual := TransferResultName(R);
    Check('точний текст результату #' + IntToStr(Ord(R)),
      Actual = ExpectedNames[R]);
    Check('повний текст результату #' + IntToStr(Ord(R)) + ' не обрізаний',
      (Length(ExpectedNames[R]) <= 255) and
      (Length(Actual) = Length(ExpectedNames[R])));
  end;

  WriteLn('vy_transfer_name: ', Checks, ' checks, ', Failures, ' failures');
  if Failures > 0 then
    Halt(1);
end.
