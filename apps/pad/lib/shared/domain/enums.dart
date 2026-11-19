library;

enum Subject {
  math,
  physics,
  chemistry,
  chinese,
  english,
  biology,
  history,
  geography,
  morality;

  static const ordered = [
    math,
    chinese,
    english,
    physics,
    chemistry,
    biology,
    history,
    geography,
    morality,
  ];
}

enum Grade { grade7, grade8, grade9 }

enum TextbookEdition { pep, bnu, ecnu, jsp, zjep, hkp, other }

enum AgeGroup { primary, junior, senior }

enum ProblemType { choice, fill, solve }

enum ProblemOrigin { bank, ai }

enum ErrorCause { misread, concept, method, calculation, careless }

enum HintStrictness { lenient, standard, strict }
