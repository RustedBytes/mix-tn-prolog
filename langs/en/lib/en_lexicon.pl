%% BEGIN SWI HEADER
:- encoding(utf8).
:- module(en_lexicon, [ en_unit/3, en_currency/5, en_scale_abbr/2, en_abbreviation/3, en_word_acronym/2,
                        en_known_acronym/1, en_month/3, en_weekday/2, en_filler/1, en_symbol_word/2,
                        en_roman_cardinal_noun/1, en_counted/1, en_letter_name/2 ]).
:- set_prolog_flag(double_quotes, chars).
%% END SWI HEADER
/*  English lexicons.
    en_unit(Written, Singular, Plural)
    en_currency(Written, Singular, Plural, SubSingular, SubPlural)
*/

en_unit("km", "kilometer", "kilometers").
en_unit("m", "meter", "meters").
en_unit("cm", "centimeter", "centimeters").
en_unit("mm", "millimeter", "millimeters").
en_unit("µm", "micrometer", "micrometers").
en_unit("nm", "nanometer", "nanometers").
en_unit("mi", "mile", "miles").
en_unit("ft", "foot", "feet").
en_unit("yd", "yard", "yards").
en_unit("km²", "square kilometer", "square kilometers").
en_unit("m²", "square meter", "square meters").
en_unit("sq ft", "square foot", "square feet").
en_unit("sq mi", "square mile", "square miles").
en_unit("m³", "cubic meter", "cubic meters").
en_unit("ha", "hectare", "hectares").
en_unit("kg", "kilogram", "kilograms").
en_unit("g", "gram", "grams").
en_unit("mg", "milligram", "milligrams").
en_unit("µg", "microgram", "micrograms").
en_unit("lb", "pound", "pounds").
en_unit("lbs", "pound", "pounds").
en_unit("oz", "ounce", "ounces").
en_unit("t", "ton", "tons").
en_unit("l", "liter", "liters").
en_unit("L", "liter", "liters").
en_unit("ml", "milliliter", "milliliters").
en_unit("mL", "milliliter", "milliliters").
en_unit("gal", "gallon", "gallons").
en_unit("fl oz", "fluid ounce", "fluid ounces").
en_unit("°C", "degree Celsius", "degrees Celsius").
en_unit("°F", "degree Fahrenheit", "degrees Fahrenheit").
en_unit("°", "degree", "degrees").
en_unit("K", "kelvin", "kelvins").
en_unit("%", "percent", "percent").
en_unit("h", "hour", "hours").
en_unit("hr", "hour", "hours").
en_unit("hrs", "hour", "hours").
en_unit("min", "minute", "minutes").
en_unit("mins", "minute", "minutes").
en_unit("s", "second", "seconds").
en_unit("sec", "second", "seconds").
en_unit("ms", "millisecond", "milliseconds").
en_unit("KB", "kilobyte", "kilobytes").
en_unit("MB", "megabyte", "megabytes").
en_unit("GB", "gigabyte", "gigabytes").
en_unit("TB", "terabyte", "terabytes").
en_unit("Mbps", "megabit per second", "megabits per second").
en_unit("Gbps", "gigabit per second", "gigabits per second").
en_unit("W", "watt", "watts").
en_unit("kW", "kilowatt", "kilowatts").
en_unit("MW", "megawatt", "megawatts").
en_unit("kWh", "kilowatt hour", "kilowatt hours").
en_unit("V", "volt", "volts").
en_unit("mAh", "milliamp hour", "milliamp hours").
en_unit("Hz", "hertz", "hertz").
en_unit("kHz", "kilohertz", "kilohertz").
en_unit("MHz", "megahertz", "megahertz").
en_unit("GHz", "gigahertz", "gigahertz").
en_unit("dB", "decibel", "decibels").
en_unit("kcal", "kilocalorie", "kilocalories").
en_unit("cal", "calorie", "calories").
en_unit("hp", "horsepower", "horsepower").
en_unit("mph", "mile per hour", "miles per hour").
en_unit("km/h", "kilometer per hour", "kilometers per hour").
en_unit("kph", "kilometer per hour", "kilometers per hour").
en_unit("m/s", "meter per second", "meters per second").
en_unit("psi", "p s i", "p s i").
en_unit("rpm", "r p m", "r p m").
en_unit("bpm", "beat per minute", "beats per minute").
en_unit("x", "times", "times").

en_currency("$", "dollar", "dollars", "cent", "cents").
en_currency("USD", "dollar", "dollars", "cent", "cents").
en_currency("US$", "dollar", "dollars", "cent", "cents").
en_currency("€", "euro", "euros", "cent", "cents").
en_currency("EUR", "euro", "euros", "cent", "cents").
en_currency("£", "pound", "pounds", "penny", "pence").
en_currency("GBP", "pound", "pounds", "penny", "pence").
en_currency("¥", "yen", "yen", "", "").
en_currency("JPY", "yen", "yen", "", "").
en_currency("₹", "rupee", "rupees", "paisa", "paise").
en_currency("INR", "rupee", "rupees", "paisa", "paise").
en_currency("₽", "ruble", "rubles", "kopeck", "kopecks").
en_currency("₺", "lira", "lira", "kurus", "kurus").
en_currency("CHF", "franc", "francs", "centime", "centimes").
en_currency("C$", "Canadian dollar", "Canadian dollars", "cent", "cents").
en_currency("A$", "Australian dollar", "Australian dollars", "cent", "cents").
en_currency("₿", "bitcoin", "bitcoins", "", "").
en_currency("BTC", "bitcoin", "bitcoins", "", "").
en_currency("¢", "cent", "cents", "", "").

en_scale_abbr("K", 1000). en_scale_abbr("k", 1000).
en_scale_abbr("M", 1000000). en_scale_abbr("m", 1000000). en_scale_abbr("mn", 1000000).
en_scale_abbr("B", 1000000000). en_scale_abbr("bn", 1000000000). en_scale_abbr("b", 1000000000).
en_scale_abbr("T", 1000000000000). en_scale_abbr("tn", 1000000000000).
en_scale_abbr("thousand", 1000). en_scale_abbr("million", 1000000). en_scale_abbr("billion", 1000000000).
en_scale_abbr("trillion", 1000000000000).

%  en_abbreviation(Written, Spoken, Context): any | before_name | after_name | before_number | after_number
en_abbreviation("Mr.", "mister", any).
en_abbreviation("Mrs.", "missus", any).
en_abbreviation("Ms.", "miz", any).
en_abbreviation("Dr.", "doctor", before_name).
en_abbreviation("Dr.", "drive", after_name).
en_abbreviation("St.", "saint", before_name).
en_abbreviation("St.", "street", after_name).
en_abbreviation("Mt.", "mount", any).
en_abbreviation("Ft.", "fort", before_name).
en_abbreviation("Prof.", "professor", any).
en_abbreviation("Gen.", "general", before_name).
en_abbreviation("Gov.", "governor", before_name).
en_abbreviation("Sen.", "senator", before_name).
en_abbreviation("Rep.", "representative", before_name).
en_abbreviation("Capt.", "captain", any).
en_abbreviation("Lt.", "lieutenant", any).
en_abbreviation("Sgt.", "sergeant", any).
en_abbreviation("Rev.", "reverend", any).
en_abbreviation("Jr.", "junior", any).
en_abbreviation("Sr.", "senior", any).
en_abbreviation("Ave.", "avenue", any).
en_abbreviation("Blvd.", "boulevard", any).
en_abbreviation("Rd.", "road", any).
en_abbreviation("Ln.", "lane", any).
en_abbreviation("Hwy.", "highway", any).
en_abbreviation("Co.", "company", any).
en_abbreviation("Corp.", "corporation", any).
en_abbreviation("Inc.", "incorporated", any).
en_abbreviation("Ltd.", "limited", any).
en_abbreviation("Dept.", "department", any).
en_abbreviation("Univ.", "university", any).
en_abbreviation("etc.", "et cetera", any).
en_abbreviation("e.g.", "for example", any).
en_abbreviation("i.e.", "that is", any).
en_abbreviation("vs.", "versus", any).
en_abbreviation("vs", "versus", any).
en_abbreviation("approx.", "approximately", any).
en_abbreviation("est.", "established", any).
en_abbreviation("No.", "number", before_number).
en_abbreviation("no.", "number", before_number).
en_abbreviation("Nos.", "numbers", before_number).
en_abbreviation("Vol.", "volume", before_number).
en_abbreviation("vol.", "volume", before_number).
en_abbreviation("p.", "page", before_number).
en_abbreviation("pp.", "pages", before_number).
en_abbreviation("ch.", "chapter", before_number).
en_abbreviation("Ch.", "chapter", before_number).
en_abbreviation("fig.", "figure", before_number).
en_abbreviation("Fig.", "figure", before_number).
en_abbreviation("sec.", "section", before_number).
en_abbreviation("U.S.", "u s", any).
en_abbreviation("U.K.", "u k", any).
en_abbreviation("U.N.", "u n", any).
en_abbreviation("E.U.", "e u", any).
en_abbreviation("a.m.", "a m", any).
en_abbreviation("p.m.", "p m", any).
en_abbreviation("A.M.", "a m", any).
en_abbreviation("P.M.", "p m", any).
en_abbreviation("Jan.", "january", any).
en_abbreviation("Feb.", "february", any).
en_abbreviation("Mar.", "march", any).
en_abbreviation("Apr.", "april", any).
en_abbreviation("Jun.", "june", any).
en_abbreviation("Jul.", "july", any).
en_abbreviation("Aug.", "august", any).
en_abbreviation("Sep.", "september", any).
en_abbreviation("Sept.", "september", any).
en_abbreviation("Oct.", "october", any).
en_abbreviation("Nov.", "november", any).
en_abbreviation("Dec.", "december", any).
en_abbreviation("Mon.", "monday", any).
en_abbreviation("Tue.", "tuesday", any).
en_abbreviation("Tues.", "tuesday", any).
en_abbreviation("Wed.", "wednesday", any).
en_abbreviation("Thu.", "thursday", any).
en_abbreviation("Thurs.", "thursday", any).
en_abbreviation("Fri.", "friday", any).
en_abbreviation("Sat.", "saturday", any).
en_abbreviation("Sun.", "sunday", any).

en_letter_name(C, [L]) :- en_lower_char_(C, L).
en_lower_char_(C, L) :- char_code(C, K), K >= 0'A, K =< 0'Z, !, K2 is K + 32, char_code(L, K2).
en_lower_char_(C, C).

%  Acronyms read as words (key -> spoken).
en_word_acronym(A, S) :- ( nonvar(A) -> wacr(L), memberchk(A-S, L) ; wacr(L), member(A-S, L) ).
wacr(["NASA"-"nasa", "NATO"-"nato", "UNESCO"-"unesco", "UNICEF"-"unicef", "FIFA"-"fifa", "UEFA"-"uefa",
      "AIDS"-"aids", "COVID"-"covid", "LASER"-"laser", "RADAR"-"radar", "SCUBA"-"scuba", "GIF"-"gif",
      "JPEG"-"jay peg", "IKEA"-"ikea", "OPEC"-"opec", "NAFTA"-"nafta", "PIN"-"pin", "RAM"-"ram",
      "ROM"-"rom", "LAN"-"lan", "WAN"-"wan", "SIM"-"sim", "CAPTCHA"-"captcha", "ASCII"-"askee",
      "SQL"-"sequel", "GIF"-"gif", "WiFi"-"wifi", "OK"-"okay", "ISIS"-"isis", "SARS"-"sars",
      "NASDAQ"-"nasdaq", "FEMA"-"fema", "OSHA"-"osha", "NOAA"-"noah", "DARPA"-"darpa",
      "GUI"-"gooey", "POTUS"-"potus", "SWAT"-"swat", "MIT"-"m i t", "TEDx"-"ted x"]).

%  Acronyms the ITN writes from single letters ("f b i" -> "FBI").
en_known_acronym(A) :- memberchk(A, ["FBI", "CIA", "NSA", "USA", "UK", "EU", "UN", "BBC", "CNN", "NBA", "NFL",
    "NHL", "MLB", "IBM", "HP", "AI", "IT", "TV", "PC", "CEO", "CFO", "CTO", "HR", "PR", "PDF", "USB", "GPS",
    "DNA", "RNA", "HIV", "ATM", "SUV", "DVD", "CD", "MBA", "PhD", "UFO", "FAQ", "API", "URL", "HTML", "CSS",
    "VIP", "IRS", "DMV", "NYC", "LA", "DC", "WHO", "IMF", "WTO", "GDP", "ID", "IQ", "BMW", "VW", "MRI",
    "ICU", "ER", "UV", "AC", "DC", "RV", "IPO", "ETF", "LLC", "SEC", "FDA", "CDC", "NIH", "EPA", "TSA"]), !.

en_month(1, "January", "jan"). en_month(2, "February", "feb"). en_month(3, "March", "mar").
en_month(4, "April", "apr"). en_month(5, "May", "may"). en_month(6, "June", "jun").
en_month(7, "July", "jul"). en_month(8, "August", "aug"). en_month(9, "September", "sep").
en_month(10, "October", "oct"). en_month(11, "November", "nov"). en_month(12, "December", "dec").
en_weekday("monday", "Monday"). en_weekday("tuesday", "Tuesday"). en_weekday("wednesday", "Wednesday").
en_weekday("thursday", "Thursday"). en_weekday("friday", "Friday"). en_weekday("saturday", "Saturday").
en_weekday("sunday", "Sunday").

en_filler(W) :- memberchk(W, ["uh", "uhh", "um", "umm", "uhm", "er", "erm", "ah", "ahh", "hmm", "mm", "mmm", "eh"]), !.

en_symbol_word("&", "and").
en_symbol_word("+", "plus").
en_symbol_word("=", "equals").
en_symbol_word("×", "times").
en_symbol_word("÷", "divided by").
en_symbol_word("±", "plus or minus").
en_symbol_word("≈", "approximately").
en_symbol_word("~", "about").
en_symbol_word("§", "section").
en_symbol_word("<", "less than").
en_symbol_word(">", "greater than").
en_symbol_word("≤", "less than or equal to").
en_symbol_word("≥", "greater than or equal to").
en_symbol_word("≠", "not equal to").

%  "World War II", "Chapter IV": Roman numerals read as cardinals after these.
en_roman_cardinal_noun(W) :- memberchk(W, ["war", "chapter", "part", "volume", "book", "act", "scene", "phase",
    "section", "title", "bowl", "article", "stage", "level", "round", "type", "class", "grade", "unit", "episode",
    "season", "appendix", "table", "figure", "series", "mark", "apollo", "rocky", "star", "final", "fantasy"]), !.

%  Counted nouns (singular or plural, lowercase): a number below ten before one becomes digits.
en_counted(W) :- member(S, ["dollar", "cent", "percent", "people", "person", "year", "month", "week", "day",
    "hour", "minute", "second", "time", "mile", "kilometer", "meter", "foot", "feet", "inch", "pound", "ounce",
    "gram", "kilogram", "liter", "gallon", "degree", "point", "goal", "game", "player", "student", "child",
    "children", "item", "page", "room", "floor", "car", "house", "member", "vote", "case", "death", "billion",
    "million", "thousand", "hundred", "o'clock", "euro", "times", "mile", "hour"]),
    ( W == S -> true ; append(S, "s", W) -> true ; append(S, "es", W) ), !.
