/// All times are local wall time at the destination, not the device's time.
typedef ForecastDay = ({String date, double high, double low, int code});

class Weather {
  static const maxForecastDays = 7;

  Iterable<ForecastDay> forecast(int count) {
    final today = DateTime.parse('${days.first.date}T00:00:00Z');
    final end = today.add(Duration(days: count));
    return days.skip(1).where((day) {
      final date = DateTime.parse('${day.date}T00:00:00Z');
      return date.isAfter(today) && !date.isAfter(end);
    });
  }

  const Weather({
    required this.time,
    required this.zone,
    required this.temperature,
    required this.apparent,
    required this.humidity,
    required this.wind,
    required this.code,
    required this.days,
  });

  final String time, zone;
  final double temperature, apparent, humidity, wind;
  final int code;
  final List<ForecastDay> days;

  static Weather? parse(Object? data) {
    if (data is! Map || data['error'] == true) {
      throw const FormatException('weather response');
    }
    final current = data['current'];
    if (current == null || (current is Map && current.isEmpty)) return null;
    final daily = data['daily'];
    final zone = data['timezone'];
    if (current is! Map || daily is! Map || zone is! String || zone.isEmpty) {
      throw const FormatException('weather sections');
    }
    final time = current['time'];
    if (time is! String ||
        time.length < 16 ||
        DateTime.tryParse(time) == null) {
      throw const FormatException('weather time');
    }
    double number(Object? value) {
      if (value is! num || !value.isFinite) {
        throw const FormatException('weather value');
      }
      return value.toDouble();
    }

    int code(Object? value) {
      if (value is! int) throw const FormatException('weather code');
      return value;
    }

    final dates = daily['time'];
    final highs = daily['temperature_2m_max'];
    final lows = daily['temperature_2m_min'];
    final codes = daily['weather_code'];
    if (dates is! List ||
        highs is! List ||
        lows is! List ||
        codes is! List ||
        dates.isEmpty ||
        dates.first != time.substring(0, 10) ||
        dates.length != highs.length ||
        dates.length != lows.length ||
        dates.length != codes.length) {
      throw const FormatException('daily weather');
    }
    final days = <ForecastDay>[];
    for (var i = 0; i < dates.length && i <= maxForecastDays; i++) {
      final date = dates[i];
      if (date is! String ||
          date.length != 10 ||
          DateTime.tryParse(date) == null) {
        throw const FormatException('forecast date');
      }
      if (i > 0 && (highs[i] == null || lows[i] == null || codes[i] == null)) {
        continue;
      }
      final high = number(highs[i]);
      final low = number(lows[i]);
      if (high < low) throw const FormatException('temperature range');
      days.add((date: date, high: high, low: low, code: code(codes[i])));
    }
    final humidity = number(current['relative_humidity_2m']);
    final wind = number(current['wind_speed_10m']);
    if (humidity < 0 || humidity > 100 || wind < 0) {
      throw const FormatException('weather range');
    }
    return Weather(
      time: time,
      zone: zone,
      temperature: number(current['temperature_2m']),
      apparent: number(current['apparent_temperature']),
      humidity: humidity,
      wind: wind,
      code: code(current['weather_code']),
      days: List.unmodifiable(days),
    );
  }
}
