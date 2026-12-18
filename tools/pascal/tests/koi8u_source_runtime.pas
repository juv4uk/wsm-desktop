{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
program koi8u_source_runtime;

{$mode objfpc}{$H-}{$codepage 21866}

uses
  SysUtils,
  cpkoi8_u,
  fpwidestring;

type
  TKoi8UString = type AnsiString(21866);

var
  Greeting: TKoi8UString;
  UkrainianGhe: TKoi8UString;
  WideGreeting: UnicodeString;
  WideGhe: UnicodeString;

procedure Require(Ok: Boolean; Code: LongInt);
begin
  if not Ok then
    Halt(Code);
end;

begin
  Greeting := 'Прив╕т';
  Require(StringCodePage(Greeting) = 21866, 1);
  Require(Length(Greeting) = 6, 2);
  WideGreeting := Greeting;
  Require(Length(WideGreeting) = 6, 3);
  Require(Ord(WideGreeting[1]) = $041F, 4);
  Require(Ord(WideGreeting[2]) = $0440, 5);
  Require(Ord(WideGreeting[3]) = $0438, 6);
  Require(Ord(WideGreeting[4]) = $0432, 7);
  Require(Ord(WideGreeting[5]) = $0456, 8);
  Require(Ord(WideGreeting[6]) = $0442, 9);

  UkrainianGhe := '╫╜';
  Require(StringCodePage(UkrainianGhe) = 21866, 10);
  Require(Length(UkrainianGhe) = 2, 11);
  WideGhe := UkrainianGhe;
  Require(Length(WideGhe) = 2, 12);
  Require(Ord(WideGhe[1]) = $0490, 13);
  Require(Ord(WideGhe[2]) = $0491, 14);

  WriteLn('KOI8U_SOURCE_RUNTIME_PASS');
end.
