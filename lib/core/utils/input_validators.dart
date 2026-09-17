abstract final class InputValidators {
  static bool isPositiveCapacity(int value) => value > 0;
  static bool isRatingValid(int value) => value >= 1 && value <= 5;
}
