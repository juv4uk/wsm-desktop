{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Виконувана оболонка Кісточки.

  Два режими:

    kistochka ФАЙЛ.pas          — розібрати й сказати, чи приймається;
    kistochka --emit ФАЙЛ.pas   — розібрати, перевірити типи й видати
                                  текст Pascal на stdout.

  Другий режим і є сенсом існування проєкту: згенерований текст можна
  скомпілювати СПРАВЖНІМ Free Pascal і порівняти поведінку. Компілятор,
  який перевіряє себе лише собою, не доводить нічого.
}

program kistochka;

{$mode objfpc}{$H-}{$J-}

uses
  kistochka_parser, kistochka_ast, kistochka_symbols, kistochka_types,
  kistochka_codegen, kistochka_backend;

const
  MaxSourceBytes = 1048576;
  MaxCodeBytes = 4194304;

type
  TSourceBuffer = array[0..MaxSourceBytes - 1] of Char;
  TCodeStorage = array[0..MaxCodeBytes - 1] of Char;

var
  Source: TSourceBuffer;
  Code: TCodeStorage;
  InputFile: Text;
  SourceLength, IoCode: LongInt;
  C: Char;
  Error: TParseError;
  Ast: TAst;
  Symbols: TSymbolTable;
  Types: TCheckContext;
  Gen: TCodeGen;
  Be: TBackend;
  BBuf: TTextBuffer;
  Buf: TCodeBuffer;
  EmitOnly: Boolean;
  AsmOnly: Boolean;
  ArgFile: string;
  Dup, TypeErrors: LongInt;
  UsesMissing, UsesBad: LongInt;
  I: LongInt;

function ReadWholeFile(const Path: string; var Buf: TSourceBuffer;
  out Len: LongInt): Boolean;
var
  F: Text;
  Ch: Char;
  R: LongInt;
begin
  Len := 0;
  Assign(F, Path);
  {$I-}
  Reset(F);
  R := IOResult;
  {$I+}
  if R <> 0 then
    Exit(False);
  while not EOF(F) do
  begin
    if Len >= MaxSourceBytes then
    begin
      Close(F);
      Exit(False);
    end;
    {$I-}
    Read(F, Ch);
    R := IOResult;
    {$I+}
    if R <> 0 then
      Break;
    Buf[Len] := Ch;
    Inc(Len);
  end;
  Close(F);
  Result := True;
end;

{ Каталог файла без імені. }
function DirOf(const Path: string): string;
var I: LongInt;
begin
  I := Length(Path);
  while (I > 0) and (Path[I] <> '/') do
    Dec(I);
  if I = 0 then
    Result := ''
  else
    Result := Copy(Path, 1, I);
end;

{ Підтягнути оголошення interface усіх «uses». }
procedure ResolveUses(var A: TAst; const MainPath: string;
  out Missing, Bad: LongInt);
var
  NameId: TNodeId;
  N: TNode;
  UnitName, Path: string;
  Src: TSourceBuffer;
  Len, Guard, I: LongInt;
  Err: TParseError;
  Decls, Tail: TNodeId;
  U: Char;
begin
  Missing := 0;
  Bad := 0;
  NameId := A.UsesList;
  Guard := 0;
  while NameId <> NoNode do
  begin
    Inc(Guard);
    if Guard > 64 then
      Break;
    N := AstNode(A, NameId);
    UnitName := '';
    for Len := 0 to N.NameLen - 1 do
      UnitName := UnitName + Source[N.NameOff + Len];
    for I := 1 to Length(UnitName) do
    begin
      U := UnitName[I];
      if (U >= 'A') and (U <= 'Z') then
        UnitName[I] := Chr(Ord(U) + 32);
    end;
    Path := DirOf(MainPath) + UnitName + '.pas';
    if not ReadWholeFile(Path, Src, Len) then
    begin
      Write(StdErr, 'Kistochka: не знайдено юніта ');
      WriteLn(StdErr, UnitName);
      Inc(Missing);
    end
    else if not ParseUnitInterfaceInto(@Src[0], Len, Err, A, Decls) then
    begin
      Write(StdErr, 'Kistochka: юніт не розібрано: ');
      Write(StdErr, UnitName);
      Write(StdErr, ', код ');
      Write(StdErr, Ord(Err.Code));
      Write(StdErr, ', рядок ');
      Write(StdErr, Err.Line);
      Write(StdErr, ', стовпець ');
      WriteLn(StdErr, Err.Column);
      Inc(Bad);
    end
    else if Decls <> NoNode then
    begin
      { НЕ ЗЛИВАЄМО в дерево програми. Імена вузлів юніта — це ЗСУВИ У
        ЙОГО ДЖЕРЕЛІ, а таблиця символів читає імена з ДЖЕРЕЛА ПРОГРАМИ.
        Злиття дало б символи з чужими іменами — тиху порчу замість
        помилки. Спершу треба дати кожному вузлу своє джерело (або
        покласти всі джерела в один буфер), і лише потім зливати.
        Друкуємо це вголос, щоб «uses» не виглядав підтриманим. }
      Write(StdErr, 'Kistochka: юніт знайдено, але не підключено (немає ');
      WriteLn(StdErr, 'простору імен на джерело): ', UnitName);
      Inc(Bad);
    end;
    NameId := N.Next;
  end;
end;

begin
  EmitOnly := (ParamCount = 2) and (ParamStr(1) = '--emit');
  AsmOnly := (ParamCount = 2) and (ParamStr(1) = '--asm');
  if EmitOnly or AsmOnly then
    ArgFile := ParamStr(2)
  else if ParamCount = 1 then
    ArgFile := ParamStr(1)
  else
  begin
    WriteLn('Використання: kistochka ФАЙЛ.pas');
    WriteLn('              kistochka --emit ФАЙЛ.pas > ВИХІД.pas');
    Halt(2);
  end;

  if not ReadWholeFile(ArgFile, Source, SourceLength) then
  begin
    WriteLn('kistochka: не вдалося прочитати ', ArgFile);
    Halt(2);
  end;

  AstClear(Ast);
  if not ParseSourceWithAst(@Source[0], SourceLength, Error, Ast) then
  begin
    Write('Kistochka: відмова, код помилки ');
    Write(Ord(Error.Code));
    Write(', рядок ');
    Write(Error.Line);
    Write(', стовпець ');
    WriteLn(Error.Column);
    Halt(1);
  end;

  { «uses»: знайти сусідні .pas і взяти ЛИШЕ їхні interface.
    Контракт юніта — це його interface; тіла чужих юнітів нам не
    потрібні й не мають потрапляти в наше дерево. }
  ResolveUses(Ast, ArgFile, UsesMissing, UsesBad);

  if not (EmitOnly or AsmOnly) then
  begin
    WriteLn('Kistochka: syntax accepted');
    Halt(0);
  end;

  SymInit(Symbols);
  SymBuildFromAst(Symbols, Ast, @Source[0], Dup);
  { Дублікат оголошення — помилка, а не побажання. Раніше лічильник
    записувався й ніде не читався: «var x: LongInt; var x: Boolean»
    проходило, перемагало перше, і перевірка типів думала, що x цілий. }
  if Dup > 0 then
  begin
    Write(StdErr, 'Kistochka: повторних оголошень ');
    WriteLn(StdErr, Dup);
  end;
  TypeInit(Types, @Ast, @Symbols, @Source[0]);
  TypeErrors := TypeCheckAll(Types);
  if TypeErrors > 0 then
  begin
    Write('Kistochka: типових помилок ');
    WriteLn(TypeErrors);
    for I := 0 to TypeErrorCount(Types) - 1 do
    begin
      Write('  рядок ');
      Write(TypeErrorAt(Types, I).Line);
      Write(', стовпець ');
      Write(TypeErrorAt(Types, I).Column);
      Write(': ');
      WriteLn(TypeErrorCodeName(TypeErrorAt(Types, I).Code));
    end;
    Halt(1);
  end;

  { --asm: власний бекенд, x86-64 без libc. }
  if AsmOnly then
  begin
    BBuf.Text := @Code[0];
    BBuf.Length := 0;
    BBuf.Capacity := MaxCodeBytes;
    BBuf.Overflow := False;
    Code[0] := #0;
    BeInit(Be, @Ast, @Source[0], @Symbols, @BBuf);
    if not BeGenerate(Be) then
    begin
      WriteLn('Kistochka: асемблер не вліз у буфер');
      Halt(1);
    end;
    { Попередження — у stderr: stdout несе асемблер, і будь-який
      зайвий рядок там ламає as («invalid character in mnemonic»). }
    if BeUnsupported(Be) > 0 then
    begin
      Write(StdErr, 'Kistochka: не підтримано вузлів ');
      WriteLn(StdErr, BeUnsupported(Be));
    end;
    I := 0;
    while (I < MaxCodeBytes) and (Code[I] <> #0) do
    begin
      Write(Code[I]);
      Inc(I);
    end;
    Halt(0);
  end;

  Buf.Text := @Code[0];
  Buf.Length := 0;
  Buf.Capacity := MaxCodeBytes;
  Buf.Overflow := False;
  Code[0] := #0;
  CgInit(Gen, @Ast, @Source[0], @Buf);
  if not CgGenerate(Gen) then
  begin
    WriteLn('Kistochka: вихідний текст не вліз у буфер');
    Halt(1);
  end;

  I := 0;
  while (I < MaxCodeBytes) and (Code[I] <> #0) do
  begin
    Write(Code[I]);
    Inc(I);
  end;
  Halt(0);
end.
