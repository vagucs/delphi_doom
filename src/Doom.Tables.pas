unit Doom.Tables;

{
  DOOM generic portado do python_doom para Delphi FireMonkey.

  Por Wagner Nunes da Silva

  vagucs@bol.com.br
  vagucs@vagucs.com.br
  vagucs@gmail.com

  www.vagucs.com.br

  Tabelas de seno, tangente e arco, iguais a doom/tables.py.
}

interface

procedure InitTables;
function FineSin(Angle: Cardinal): Integer;
function FineCos(Angle: Cardinal): Integer;
function FineTangentAt(Index: Integer): Integer;
function TanToAngle(Index: Integer): Cardinal;
function SlopeDiv(Num, Den: Integer): Integer;
function AngleTo(X1, Y1, X2, Y2: Integer): Cardinal;

implementation

uses
  Doom.Compat;

const
  FINEANGLES = 8192;
  FINEMASK = 8191;
  SLOPERANGE = 2048;
  ANG90 = $40000000;
  ANG180 = $80000000;
{$I Doom.Tables.inc}

procedure InitTables;
begin
end;

function FineIndex(Angle: Cardinal): Integer;
begin
  Result := (Angle shr 19) and FINEMASK;
end;

function FineSin(Angle: Cardinal): Integer;
begin
  Result := BAKE_SIN[FineIndex(Angle)];
end;

function FineCos(Angle: Cardinal): Integer;
begin
  Result := BAKE_SIN[FineIndex(Angle) + FINEANGLES div 4];
end;

function FineTangentAt(Index: Integer): Integer;
begin
  if Index < 0 then
    Index := 0;
  if Index > High(BAKE_TAN) then
    Index := High(BAKE_TAN);
  Result := BAKE_TAN[Index];
end;

function TanToAngle(Index: Integer): Cardinal;
begin
  if Index < 0 then
    Index := 0;
  if Index > SLOPERANGE then
    Index := SLOPERANGE;
  Result := BAKE_ATAN[Index];
end;

function AngleTo(X1, Y1, X2, Y2: Integer): Cardinal;
var
  X, Y: Integer;
begin
  X := AsI32(Int64(X2) - X1);
  Y := AsI32(Int64(Y2) - Y1);
  if (X = 0) and (Y = 0) then
    Exit(0);
  if X >= 0 then
  begin
    if Y >= 0 then
    begin
      if X > Y then
        Exit(TanToAngle(SlopeDiv(Y, X)));
      Exit(AsU32(Int64(ANG90) - 1 - TanToAngle(SlopeDiv(X, Y))));
    end;
    Y := -Y;
    if X > Y then
      Exit(AsU32(-Int64(TanToAngle(SlopeDiv(Y, X)))));
    Exit(AsU32($C0000000 + Int64(TanToAngle(SlopeDiv(X, Y)))));
  end;
  X := -X;
  if Y >= 0 then
  begin
    if X > Y then
      Exit(AsU32(Int64(ANG180) - 1 - TanToAngle(SlopeDiv(Y, X))));
    Exit(AsU32(Int64(ANG90) + TanToAngle(SlopeDiv(X, Y))));
  end;
  Y := -Y;
  if X > Y then
    Exit(AsU32(Int64(ANG180) + TanToAngle(SlopeDiv(Y, X))));
  Result := AsU32($C0000000 - 1 - Int64(TanToAngle(SlopeDiv(X, Y))));
end;

function SlopeDiv(Num, Den: Integer): Integer;
var
  Ans: Int64;
begin
  if Den < 512 then
    Exit(SLOPERANGE);
  Ans := (Int64(Num) shl 3) div (Den shr 8);
  if Ans > SLOPERANGE then
    Ans := SLOPERANGE;
  if Ans < 0 then
    Ans := 0;
  Result := Integer(Ans);
end;

end.
