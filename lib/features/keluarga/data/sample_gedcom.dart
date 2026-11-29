/// A small made-up family (not real people) to try AkarKeluarga before
/// importing your own GEDCOM file. Also used by the tests.
const sampleGedcom = '''
0 HEAD
1 SOUR AkarKeluarga
1 CHAR UTF-8
0 @I1@ INDI
1 NAME Amir /bin Hassan/
1 SEX M
1 BIRT
2 DATE 14 MAR 1985
2 PLAC Kuala Lumpur, Malaysia
1 FAMC @F1@
0 @I2@ INDI
1 NAME Hassan /bin Yusof/
1 SEX M
1 BIRT
2 DATE 2 JUN 1955
2 PLAC Ipoh, Perak
1 FAMS @F1@
1 FAMC @F2@
0 @I3@ INDI
1 NAME Salmah /binti Daud/
1 SEX F
1 BIRT
2 DATE 9 DEC 1958
2 PLAC Georgetown, Penang
1 FAMS @F1@
1 FAMC @F3@
0 @I4@ INDI
1 NAME Aisyah /binti Hassan/
1 SEX F
1 BIRT
2 DATE 21 JAN 1982
1 FAMC @F1@
0 @I5@ INDI
1 NAME Hakim /bin Hassan/
1 SEX M
1 BIRT
2 DATE 30 AUG 1990
1 FAMC @F1@
0 @I6@ INDI
1 NAME Yusof /bin Ahmad/
1 SEX M
1 BIRT
2 DATE 1920
2 PLAC Padang, Sumatra
1 DEAT
2 DATE 1990
2 PLAC Ipoh, Perak
1 FAMS @F2@
0 @I7@ INDI
1 NAME Zainab /binti Musa/
1 SEX F
1 BIRT
2 DATE 1925
1 DEAT
2 DATE 2001
1 FAMS @F2@
0 @I8@ INDI
1 NAME Daud /bin Ismail/
1 SEX M
1 DEAT Y
1 FAMS @F3@
0 @I9@ INDI
1 NAME Mariam /binti Omar/
1 SEX F
1 BIRT
2 DATE ABT 1930
1 DEAT
2 DATE 1962
2 PLAC Penang
1 FAMS @F3@
0 @F1@ FAM
1 HUSB @I2@
1 WIFE @I3@
1 CHIL @I4@
1 CHIL @I1@
1 CHIL @I5@
1 MARR
2 DATE 5 MAY 1980
0 @F2@ FAM
1 HUSB @I6@
1 WIFE @I7@
1 CHIL @I2@
1 MARR
2 DATE 1950
0 @F3@ FAM
1 HUSB @I8@
1 WIFE @I9@
1 CHIL @I3@
0 TRLR
''';
