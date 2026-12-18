{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Самотест розбору д╕агностик FPC: координати, severity та UTF-8 шляхи. }
program vy_fpc_diag_selftest;

{$mode objfpc}{$H+}

uses
  SysUtils, vy_fpc_diag;

var
  Checks, Failed: LongInt;
  D: TFpcDiagnostic;

procedure Check(Ok: Boolean; const Name: string);
begin
  Inc(Checks);
  if Ok then WriteLn('PASS ', Name)
  else begin Inc(Failed); WriteLn('FAIL ', Name); end;
end;

begin
  Checks := 0;
  Failed := 0;

  Check(FpcDiagnosticParseLine(
    '/tmp/'#$F0#$D2#$CF#$A4#$CB#$D4' '#$A6#$DA' '#$D0#$D2#$CF#$C2#$A6#$CC#$CF#$CD'/'#$CD#$CF#$C4#$D5#$CC#$D8'(7,19) Error: '#$CE#$C5#$D7#$A6#$C4#$CF#$CD#$C9#$CA' '#$A6#$C4#$C5#$CE#$D4#$C9#$C6#$A6#$CB#$C1#$D4#$CF#$D2'',
    D), #$CB#$C9#$D2#$C9#$CC#$C9#$DE#$CE#$C9#$CA' '#$DB#$CC#$D1#$C8' '#$A6' '#$D0#$D2#$CF#$C2#$A6#$CC#$C9' '#$D2#$CF#$DA#$C2#$C9#$D2#$C1#$C0#$D4#$D8#$D3#$D1'');
  Check((D.FileName = '/tmp/'#$F0#$D2#$CF#$A4#$CB#$D4' '#$A6#$DA' '#$D0#$D2#$CF#$C2#$A6#$CC#$CF#$CD'/'#$CD#$CF#$C4#$D5#$CC#$D8'') and
    (D.Line = 7) and (D.Column = 19) and (D.Kind = fdkError) and
    (D.MessageText = #$CE#$C5#$D7#$A6#$C4#$CF#$CD#$C9#$CA' '#$A6#$C4#$C5#$CE#$D4#$C9#$C6#$A6#$CB#$C1#$D4#$CF#$D2''), #$D0#$CF#$CC#$D1' '#$D0#$CF#$CD#$C9#$CC#$CB#$C9' '#$D4#$CF#$DE#$CE#$A6'');

  Check(FpcDiagnosticParseLine('unit(12,3) Warning: test warning'#13, D) and
    (D.Kind = fdkWarning) and (D.Line = 12) and (D.Column = 3),
    #$D0#$CF#$D0#$C5#$D2#$C5#$C4#$D6#$C5#$CE#$CE#$D1' '#$D4#$C1' CRLF');
  Check(FpcDiagnosticParseLine('unit(2,1) Fatal: fatal text', D) and
    (D.Kind = fdkFatal), 'fatal '#$C4#$A6#$C1#$C7#$CE#$CF#$D3#$D4#$C9#$CB#$C1'');
  Check(FpcDiagnosticParseLine('unit(4) Note: note text', D) and
    (D.Kind = fdkNote) and (D.Line = 4) and (D.Column = 0),
    #$C4#$A6#$C1#$C7#$CE#$CF#$D3#$D4#$C9#$CB#$C1' '#$C2#$C5#$DA' '#$D3#$D4#$CF#$D7#$D0#$C3#$D1'');
  Check(FpcDiagnosticParseLine('dir(name)/unit(8,2) Hint: hint text', D) and
    (D.FileName = 'dir(name)/unit'), #$C4#$D5#$D6#$CB#$C9' '#$D7' '#$A6#$CD#$C5#$CE#$A6' '#$DB#$CC#$D1#$C8#$D5'');
  Check(FpcDiagnosticParseLine('unit(9,4) Error: unexpected token (near "x")', D) and
    (D.Line = 9) and (D.Column = 4) and
    (D.MessageText = 'unexpected token (near "x")'),
    #$C4#$D5#$D6#$CB#$C9' '#$D7' '#$D4#$C5#$CB#$D3#$D4#$A6' '#$C4#$A6#$C1#$C7#$CE#$CF#$D3#$D4#$C9#$CB#$C9' '#$CE#$C5' '#$D0#$CC#$D5#$D4#$C1#$C0#$D4#$D8#$D3#$D1' '#$DA' '#$CB#$CF#$CF#$D2#$C4#$C9#$CE#$C1#$D4#$C1#$CD#$C9'');
  Check(not FpcDiagnosticParseLine('Compiling unit.pas', D),
    #$D2#$D1#$C4#$CF#$CB' '#$D0#$D2#$CF#$C7#$D2#$C5#$D3#$D5' '#$A6#$C7#$CE#$CF#$D2#$D5#$A4#$D4#$D8#$D3#$D1'');
  Check(not FpcDiagnosticParseLine('Error: '#$C6#$C1#$CA#$CC' '#$CE#$C5' '#$DA#$CE#$C1#$CA#$C4#$C5#$CE#$CF'', D),
    #$C7#$CC#$CF#$C2#$C1#$CC#$D8#$CE#$C1' '#$D0#$CF#$CD#$C9#$CC#$CB#$C1' '#$C2#$C5#$DA' '#$CB#$CF#$CF#$D2#$C4#$C9#$CE#$C1#$D4' '#$CE#$C5' '#$CD#$C1#$D3#$CB#$D5#$A4#$D4#$D8#$D3#$D1'');
  Check(not FpcDiagnosticParseLine('unit(0,2) Error: bad line', D),
    #$CE#$D5#$CC#$D8#$CF#$D7#$C1' '#$CB#$CF#$CF#$D2#$C4#$C9#$CE#$C1#$D4#$C1' '#$D7#$A6#$C4#$C8#$C9#$CC#$D1#$A4#$D4#$D8#$D3#$D1'');

  WriteLn(#$F0#$C5#$D2#$C5#$D7#$A6#$D2#$CF#$CB': ', Checks, ', '#$D0#$D2#$CF#$D7#$C1#$CC#$A6#$D7': ', Failed);
  if Failed > 0 then Halt(1);
end.
