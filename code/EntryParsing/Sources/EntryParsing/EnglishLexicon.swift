import Foundation

/// The English words the parser knows, British and American: direction cues, money words,
/// payment methods, merchants in the UK, the US and Portugal, category names (the app's English
/// ones) and keywords, dates and the small words it trims from titles.
enum EnglishLexicon {
    // MARK: Direction

    /// Words and phrases that give the direction. The matcher takes the longest one, so "got
    /// paid" beats "got", "paid me" beats "paid" and "made a payment" beats "made".
    static let directionCues: [Phrase<DirectionCue>] = {
        let expense = [
            "spent", "spend", "spends", "paid", "pay", "pays", "bought", "buy", "buys", "purchased",
            "ordered", "cost", "costs", "costing", "charged", "charged me", "gave", "sent", "lent",
            "loaned", "donated", "tipped", "topped up", "filled up", "booked", "renewed", "picked up",
            "grabbed", "shelled out", "forked out", "splashed out", "splurged", "blew", "lost",
            "made a payment", "made a purchase", "paid back", "paid off",
        ]
        let weakExpense = [
            "was", "were", "is", "are", "it's", "its", "that's", "came to", "comes to", "come to",
            "totalled", "totaled",
        ]
        let income = [
            "received", "receive", "receives", "got paid", "get paid", "gets paid", "getting paid",
            "got paid back", "was paid", "were paid", "been paid", "got back", "get back",
            "got refunded", "got reimbursed", "was refunded", "was reimbursed", "refunded",
            "reimbursed", "refunded me", "reimbursed me", "paid me", "paid us", "paid me back",
            "paid us back", "pays me", "gave me", "gave us", "sent me", "sent us", "lent me",
            "lent us", "earned", "earn", "earns", "made", "make", "makes", "won", "sold",
            "came in", "comes in", "cashed", "cash back",
            // "Pay" as a noun: "my pay came in", "holiday pay was 400".
            "my pay", "our pay", "the pay", "his pay", "her pay", "their pay", "your pay",
            "holiday pay", "sick pay", "back pay", "overtime pay", "monthly pay", "weekly pay",
            "take-home pay",
        ]
        var cues = expense.map { Phrase($0, DirectionCue(.expense)) }
        cues += weakExpense.map { Phrase($0, DirectionCue(.expense, isWeak: true)) }
        cues += ["got", "get", "gets"].map { Phrase($0, DirectionCue(.expense, isWeak: true, isIncomeBeforeFrom: true)) }
        cues += income.map { Phrase($0, DirectionCue(.income)) }
        cues += ["transferred", "wired"].map { Phrase($0, DirectionCue(.expense, impliedMethod: .transfer)) }
        cues += ["transferred me", "transferred us", "wired me"].map { Phrase($0, DirectionCue(.income, impliedMethod: .transfer)) }
        return cues
    }()

    /// Income nouns clear enough to outweigh "was" or "got" ("my salary was 2,000").
    static let clearIncomeNouns: Set<String> = [
        "salary", "wages", "wage", "paycheck", "paycheque", "pension", "bonus", "refund",
        "reimbursement", "rebate", "cashback", "dividend", "dividends",
    ]

    /// Words that make a movement income even without a verb: "salary 2000".
    static let incomeNouns: Set<String> = clearIncomeNouns

    /// Words before a number that make it money even without a currency: "paid 15", "for 30".
    static let moneyVerbs: Set<String> = [
        "spent", "spend", "spends", "paid", "pay", "pays", "bought", "buy", "buys", "purchased",
        "ordered", "cost", "costs", "costing", "charged", "charge", "gave", "give", "sent", "send",
        "lent", "loaned", "donated", "tipped", "topped", "filled", "booked", "renewed", "picked",
        "grabbed", "shelled", "forked", "splashed", "splurged", "blew", "lost", "transferred",
        "wired", "was", "were", "is", "are", "it's", "its", "that's", "came", "comes", "totalled",
        "totaled", "total", "got", "get", "gets", "received", "receive", "receives", "earned",
        "earn", "earns", "made", "make", "makes", "won", "sold", "refunded", "reimbursed", "cashed",
        "for", "price", "priced", "worth",
    ]

    /// Words that may sit between a money word and its number: "paid about 15", "cost me 20",
    /// "topped up 20".
    static let wordsBeforeNumber: Set<String> = [
        "about", "around", "roughly", "approximately", "approx", "like", "almost", "nearly", "just",
        "only", "over", "under", "me", "us", "him", "her", "them", "another", "a", "an", "the",
        "extra", "maybe", "probably", "exactly", "some", "up", "out", "back", "off",
    ]

    /// Words kept with the verb and amount after them when a clause is cut: "…at Tesco I paid
    /// 15 for dinner".
    static let verbCompanions: Set<String> = [
        "i", "we", "they", "he", "she", "you", "also", "then", "just", "about", "around", "roughly",
        "like", "only", "another", "have", "had", "i've", "we've", "they've", "i'd", "we'd",
    ]

    // MARK: Money words

    /// Currency words after a number. "Pounds", "quid", "dollars" and "bucks" are the region's
    /// pound or dollar, else sterling and the US dollar.
    static let currencyWords: [String: CurrencyMention] = [
        "euro": .code("EUR"), "euros": .code("EUR"), "eur": .code("EUR"),
        "pound": .pound, "pounds": .pound, "quid": .pound, "sterling": .code("GBP"), "gbp": .code("GBP"),
        "dollar": .dollar, "dollars": .dollar, "buck": .dollar, "bucks": .dollar, "usd": .code("USD"),
        "yen": .code("JPY"), "franc": .code("CHF"), "francs": .code("CHF"), "reais": .code("BRL"),
        // Build 9: other currencies by name.
        "kwanza": .code("AOA"), "kwanzas": .code("AOA"), "kuanza": .code("AOA"), "kuanzas": .code("AOA"),
        "escudo": .code("CVE"), "escudos": .code("CVE"),
        "metical": .code("MZN"), "meticals": .code("MZN"), "meticais": .code("MZN"), "dobras": .code("STN"),
        "krona": .code("SEK"), "kronor": .code("SEK"), "koruna": .code("CZK"), "korunas": .code("CZK"),
        "korun": .code("CZK"), "krone": CurrencyRules.nordicKroner, "kroner": CurrencyRules.nordicKroner,
        "crowns": CurrencyRules.crowns, "zloty": .code("PLN"), "zlotys": .code("PLN"), "zlotych": .code("PLN"),
        "forint": .code("HUF"), "forints": .code("HUF"), "lira": .code("TRY"), "liras": .code("TRY"),
        "lev": .code("BGN"), "leva": .code("BGN"), "hryvnia": .code("UAH"), "hryvnias": .code("UAH"),
        "rouble": CurrencyRules.roubles, "roubles": CurrencyRules.roubles,
        "ruble": CurrencyRules.roubles, "rubles": CurrencyRules.roubles,
        "yuan": .code("CNY"), "renminbi": .code("CNY"), "rand": .code("ZAR"), "rands": .code("ZAR"),
        "baht": .code("THB"), "shekel": .code("ILS"), "shekels": .code("ILS"), "ringgit": .code("MYR"),
        "dong": .code("VND"), "naira": .code("NGN"), "rupiah": .code("IDR"),
        "peso": CurrencyRules.pesos, "pesos": CurrencyRules.pesos,
        "rupee": CurrencyRules.rupees, "rupees": CurrencyRules.rupees,
        "dinar": CurrencyRules.dinars, "dinars": CurrencyRules.dinars,
        "dirham": CurrencyRules.dirhams, "dirhams": CurrencyRules.dirhams,
        "riyal": CurrencyRules.riyals, "riyals": CurrencyRules.riyals, "rial": CurrencyRules.riyals, "rials": CurrencyRules.riyals,
        "shillings": CurrencyRules.shillings,
    ]

    /// The words before a currency word that say which currency it is, folded: "swiss francs",
    /// "canadian dollars", "czech koruna".
    static let currencyQualifiers: [String: [String: String]] = CurrencyRules.qualifiers([
        (["francs", "franc"], ["swiss": "CHF", "cfa": "XOF"]),
        (["dollars", "dollar", "bucks"], [
            "us": "USD", "american": "USD", "canadian": "CAD", "australian": "AUD", "singapore": "SGD",
            "singaporean": "SGD", "jamaican": "JMD", "namibian": "NAD", "taiwan": "TWD", "taiwanese": "TWD",
        ]),
        (["pounds", "pound"], ["british": "GBP", "egyptian": "EGP", "lebanese": "LBP"]),
        (["krona", "kronor"], ["swedish": "SEK", "icelandic": "ISK"]),
        (["krone", "kroner"], ["norwegian": "NOK", "danish": "DKK"]),
        (["koruna", "korunas", "korun"], ["czech": "CZK"]),
        (["crowns"], ["swedish": "SEK", "norwegian": "NOK", "danish": "DKK", "czech": "CZK", "icelandic": "ISK"]),
        (["pesos", "peso"], [
            "mexican": "MXN", "argentine": "ARS", "argentinian": "ARS", "chilean": "CLP", "colombian": "COP",
            "uruguayan": "UYU", "philippine": "PHP", "dominican": "DOP", "cuban": "CUP",
        ]),
        (["rupees", "rupee"], ["indian": "INR", "pakistani": "PKR", "nepalese": "NPR", "nepali": "NPR", "mauritian": "MUR"]),
        (["dinars", "dinar"], [
            "tunisian": "TND", "algerian": "DZD", "kuwaiti": "KWD", "jordanian": "JOD", "serbian": "RSD",
            "iraqi": "IQD", "libyan": "LYD", "bahraini": "BHD",
        ]),
        (["dirhams", "dirham"], ["moroccan": "MAD", "emirati": "AED", "uae": "AED"]),
        (["roubles", "rouble", "rubles", "ruble"], ["russian": "RUB", "belarusian": "BYN"]),
        (["riyals", "riyal", "rials", "rial"], ["saudi": "SAR", "qatari": "QAR", "omani": "OMR", "yemeni": "YER", "iranian": "IRR"]),
        (["shillings"], ["kenyan": "KES", "ugandan": "UGX", "tanzanian": "TZS", "somali": "SOS"]),
        (["lira", "liras"], ["turkish": "TRY"]),
        (["yen"], ["japanese": "JPY"]),
        (["yuan"], ["chinese": "CNY"]),
    ])

    /// Words for the minor unit. "Pence", "p" and "penny" are a pound's; "cents" are the
    /// amount's own currency's.
    static let centWords: Set<String> = ["cent", "cents", "c", "p", "pence", "penny", "pennies"]
    static let centWordCurrencies: [String: CurrencyMention] = ["p": .pound, "pence": .pound, "penny": .pound, "pennies": .pound]

    /// Words that multiply a number by a thousand: "2 grand", "5k".
    static let thousandWords: Set<String> = ["grand", "k"]

    /// Words that may follow an amount of money ("15 for dinner"). The words ending in "s" matter
    /// most: after a number, any other one counts things ("2 coffees").
    static let wordsAfterMoney: Set<String> = [
        "on", "for", "at", "in", "to", "from", "with", "by", "via", "into", "onto", "towards",
        "toward", "and", "or", "plus", "then", "today", "yesterday", "tonight", "this", "that",
        "last", "each", "cash", "back", "total", "worth", "of", "off", "his", "its", "as", "was",
        "is", "us", "less", "minus", "so", "also", "too", "already", "again", "afterwards",
        "always", "yes", "thus", "unless", "perhaps", "besides", "across",
    ]

    /// Nouns that count things although they do not end in "s": "dinner for 2 people".
    static let countNouns: Set<String> = ["people", "children", "men", "women", "pax"]

    // MARK: Clauses

    /// Words that start a new movement: "…, paid 15 for dinner **and** received 120…".
    static let clauseBreakWords: Set<String> = ["and", "then", "plus", "also"]

    // MARK: Titles

    /// Small words trimmed from either end of a title.
    static let edgeWords: Set<String> = [
        "at", "on", "in", "for", "to", "from", "of", "with", "by", "into", "onto", "via", "the", "a",
        "an", "some", "any", "my", "our", "your", "his", "her", "their", "its", "this", "that",
        "these", "those", "and", "or", "but", "i", "i'm", "i've", "i'd", "i'll", "we", "we've",
        "we'd", "we're", "you", "it", "it's", "me", "us", "them", "him", "he", "she", "they", "was",
        "were", "is", "are", "be", "been", "have", "has", "had", "do", "did", "just", "so", "there",
        "here", "then", "also", "one", "when", "while", "after", "before", "during", "as", "per",
        "each", "plus", "worth", "back", "up",
    ]

    /// Words that add nothing to a title.
    static let fillerWords: Set<String> = [
        "about", "around", "roughly", "approximately", "approx", "like", "just", "only", "almost",
        "nearly", "really", "basically", "actually", "maybe", "probably", "um", "uh", "er", "erm",
        "hmm", "so", "well", "ok", "okay", "also", "too", "again", "ish", "anyway",
    ]

    /// Multi-word fillers.
    static let fillerPhrases: [Phrase<Bool>] = [
        "more or less", "or so", "give or take", "something like", "round about", "just over",
        "just under", "a bit over", "a bit under", "a little over", "a little under",
        "or something",
        // How often, which says nothing about what the money was for: "9.99 a month for Spotify".
        "a month", "per month", "a week", "per week", "a year", "per year", "every month",
        "each month",
    ].map { Phrase($0, true) }

    // MARK: Payment methods

    /// A bare "card" is no method ("a birthday card"); "by card", "my card" and "debit card" are.
    static let paymentPhrases: [Phrase<PaymentMethodHint>] = [
        Phrase("Apple Pay", .applePay),
        Phrase("MB WAY", .mbway), Phrase("MBWay", .mbway), Phrase("MB-Way", .mbway), Phrase("M B Way", .mbway),
        Phrase("meal card", .mealCard), Phrase("meal voucher", .mealCard), Phrase("meal vouchers", .mealCard),
        Phrase("Edenred", .mealCard), Phrase("Coverflex", .mealCard), Phrase("Pluxee", .mealCard),
        Phrase("Sodexo", .mealCard), Phrase("ticket restaurant", .mealCard),
        Phrase("direct debit", .directDebit), Phrase("autopay", .directDebit), Phrase("auto-pay", .directDebit),
        Phrase("auto pay", .directDebit),
        Phrase("debit card", .card), Phrase("credit card", .card), Phrase("bank card", .card),
        Phrase("my card", .card), Phrase("by card", .card), Phrase("with card", .card), Phrase("on card", .card),
        Phrase("card payment", .card), Phrase("contactless", .card), Phrase("Visa", .card),
        Phrase("Mastercard", .card), Phrase("Amex", .card), Phrase("American Express", .card),
        Phrase("Multibanco", .multibanco), Phrase("Multibanco reference", .multibanco),
        Phrase("cash", .cash), Phrase("in cash", .cash), Phrase("in notes", .cash),
        Phrase("bank transfer", .transfer), Phrase("wire transfer", .transfer), Phrase("transfer", .transfer),
        Phrase("standing order", .transfer), Phrase("Venmo", .transfer), Phrase("Zelle", .transfer),
        Phrase("BACS", .transfer), Phrase("IBAN", .transfer),
    ]

    /// Words that introduce a payment method ("with my card", "by bank transfer"); trimmed with it.
    static let paymentLeadWords: Set<String> = [
        "with", "by", "on", "in", "via", "using", "through", "my", "the", "a", "an", "our", "over",
    ]

    // MARK: Merchants

    /// Well-known merchants in the UK, the US and Portugal, with their category. Names that are
    /// also common words match only as written ("Boots", "Target", "Shell").
    static let merchants: [Phrase<CategoryHint>] = [
        // Groceries
        Phrase("Tesco", .groceries), Phrase("Tesco Express", .groceries), Phrase("Tesco Extra", .groceries),
        Phrase("Sainsbury's", .groceries), Phrase("Sainsburys", .groceries), Phrase("Sainsbury", .groceries),
        Phrase("Asda", .groceries), Phrase("Morrisons", .groceries), Phrase("Morrison's", .groceries),
        Phrase("Waitrose", .groceries), Phrase("Ocado", .groceries), Phrase("Co-op", .groceries),
        Phrase("M&S", .groceries), Phrase("Marks & Spencer", .groceries), Phrase("Marks and Spencer", .groceries),
        Phrase("Lidl", .groceries), Phrase("Aldi", .groceries), Phrase("Spar", .groceries),
        Phrase("Londis", .groceries), Phrase("Budgens", .groceries), Phrase("One Stop", .groceries, exactCase: true),
        Phrase("Whole Foods", .groceries, exactCase: true), Phrase("Trader Joe's", .groceries),
        Phrase("Trader Joes", .groceries), Phrase("Kroger", .groceries), Phrase("Safeway", .groceries),
        Phrase("Publix", .groceries), Phrase("Wegmans", .groceries), Phrase("Albertsons", .groceries),
        Phrase("Food Lion", .groceries), Phrase("H-E-B", .groceries), Phrase("Costco", .groceries),
        Phrase("Walmart", .groceries), Phrase("Instacart", .groceries), Phrase("Sam's Club", .groceries),
        Phrase("Continente", .groceries), Phrase("Pingo Doce", .groceries), Phrase("Mercadona", .groceries),
        Phrase("Intermarché", .groceries), Phrase("Minipreço", .groceries), Phrase("Auchan", .groceries),
        Phrase("Meu Super", .groceries), Phrase("Froiz", .groceries), Phrase("Recheio", .groceries),
        Phrase("Makro", .groceries), Phrase("Celeiro", .groceries),
        // Eating out
        Phrase("McDonald's", .restaurants), Phrase("McDonalds", .restaurants), Phrase("Mc Donalds", .restaurants),
        Phrase("Burger King", .restaurants), Phrase("KFC", .restaurants), Phrase("Subway", .restaurants, exactCase: true),
        Phrase("Starbucks", .restaurants), Phrase("Costa", .restaurants, exactCase: true),
        Phrase("Costa Coffee", .restaurants), Phrase("Caffè Nero", .restaurants), Phrase("Pret", .restaurants),
        Phrase("Pret a Manger", .restaurants), Phrase("Greggs", .restaurants), Phrase("Nando's", .restaurants),
        Phrase("Nandos", .restaurants), Phrase("Wagamama", .restaurants), Phrase("Pizza Express", .restaurants),
        Phrase("PizzaExpress", .restaurants), Phrase("Pizza Hut", .restaurants), Phrase("Domino's", .restaurants),
        Phrase("Dominos", .restaurants), Phrase("Papa John's", .restaurants), Phrase("Papa Johns", .restaurants),
        Phrase("Five Guys", .restaurants, exactCase: true), Phrase("Wetherspoons", .restaurants),
        Phrase("Itsu", .restaurants), Phrase("Deliveroo", .restaurants), Phrase("Just Eat", .restaurants),
        Phrase("Uber Eats", .restaurants), Phrase("DoorDash", .restaurants), Phrase("Grubhub", .restaurants),
        Phrase("Chipotle", .restaurants), Phrase("Taco Bell", .restaurants), Phrase("Wendy's", .restaurants),
        Phrase("Dunkin", .restaurants), Phrase("Dunkin Donuts", .restaurants), Phrase("Chick-fil-A", .restaurants),
        Phrase("Panera", .restaurants), Phrase("Shake Shack", .restaurants), Phrase("Tim Hortons", .restaurants),
        Phrase("Krispy Kreme", .restaurants), Phrase("Telepizza", .restaurants), Phrase("H3", .restaurants),
        Phrase("Padaria Portuguesa", .restaurants), Phrase("Glovo", .restaurants), Phrase("Bolt Food", .restaurants),
        Phrase("Honorato", .restaurants),
        // Fuel
        Phrase("BP", .fuel), Phrase("Shell", .fuel, exactCase: true), Phrase("Esso", .fuel),
        Phrase("Texaco", .fuel), Phrase("Chevron", .fuel), Phrase("Exxon", .fuel), Phrase("ExxonMobil", .fuel),
        Phrase("Mobil", .fuel), Phrase("Sunoco", .fuel), Phrase("Valero", .fuel), Phrase("Galp", .fuel),
        Phrase("Repsol", .fuel), Phrase("Cepsa", .fuel), Phrase("Moeve", .fuel), Phrase("Prio", .fuel),
        // Transport
        Phrase("Uber", .transport), Phrase("Lyft", .transport), Phrase("Bolt", .transport, exactCase: true),
        Phrase("Free Now", .transport, exactCase: true), Phrase("Addison Lee", .transport), Phrase("TfL", .transport),
        Phrase("Oyster", .transport, exactCase: true), Phrase("Trainline", .transport),
        Phrase("National Rail", .transport), Phrase("Avanti", .transport), Phrase("LNER", .transport),
        Phrase("GWR", .transport), Phrase("Thameslink", .transport), Phrase("ScotRail", .transport),
        Phrase("Eurostar", .transport), Phrase("Amtrak", .transport), Phrase("Greyhound", .transport),
        Phrase("Megabus", .transport), Phrase("National Express", .transport), Phrase("Flixbus", .transport),
        Phrase("British Airways", .transport), Phrase("easyJet", .transport), Phrase("Ryanair", .transport),
        Phrase("Jet2", .transport), Phrase("Wizz Air", .transport), Phrase("TAP", .transport, exactCase: true),
        Phrase("MTA", .transport, exactCase: true), Phrase("BART", .transport, exactCase: true),
        Phrase("Citi Bike", .transport), Phrase("Santander Cycles", .transport), Phrase("CP", .transport, exactCase: true),
        Phrase("Carris", .transport), Phrase("Metro de Lisboa", .transport), Phrase("Metro do Porto", .transport),
        Phrase("Fertagus", .transport), Phrase("Transtejo", .transport), Phrase("Rede Expressos", .transport),
        Phrase("Cabify", .transport), Phrase("Navegante", .transport), Phrase("Andante", .transport, exactCase: true),
        // Tolls
        Phrase("Via Verde", .tolls), Phrase("Brisa", .tolls), Phrase("Dart Charge", .tolls), Phrase("E-ZPass", .tolls),
        Phrase("EZ Pass", .tolls), Phrase("EZPass", .tolls), Phrase("FasTrak", .tolls), Phrase("SunPass", .tolls),
        Phrase("ULEZ", .tolls),
        // Utilities
        Phrase("British Gas", .utilities), Phrase("Octopus Energy", .utilities), Phrase("Octopus", .utilities, exactCase: true),
        Phrase("EDF", .utilities), Phrase("OVO", .utilities), Phrase("OVO Energy", .utilities),
        Phrase("Scottish Power", .utilities), Phrase("ScottishPower", .utilities), Phrase("Thames Water", .utilities),
        Phrase("Severn Trent", .utilities), Phrase("Anglian Water", .utilities), Phrase("Con Edison", .utilities),
        Phrase("ConEd", .utilities), Phrase("PG&E", .utilities), Phrase("Duke Energy", .utilities),
        Phrase("EDP", .utilities), Phrase("EPAL", .utilities), Phrase("Endesa", .utilities),
        Phrase("Iberdrola", .utilities), Phrase("Goldenergy", .utilities), Phrase("Galp Energia", .utilities),
        // Phone & internet
        Phrase("Vodafone", .telecom), Phrase("EE", .telecom, exactCase: true), Phrase("O2", .telecom),
        Phrase("Virgin Media", .telecom), Phrase("Sky", .telecom, exactCase: true), Phrase("BT", .telecom, exactCase: true),
        Phrase("giffgaff", .telecom), Phrase("Tesco Mobile", .telecom), Phrase("Lebara", .telecom),
        Phrase("Lycamobile", .telecom), Phrase("Verizon", .telecom), Phrase("AT&T", .telecom),
        Phrase("T-Mobile", .telecom), Phrase("Comcast", .telecom), Phrase("Xfinity", .telecom),
        Phrase("Spectrum", .telecom, exactCase: true), Phrase("MEO", .telecom), Phrase("NOS", .telecom, exactCase: true),
        Phrase("Digi", .telecom), Phrase("Nowo", .telecom), Phrase("Uzo", .telecom),
        // Insurance
        Phrase("Aviva", .insurance), Phrase("Direct Line", .insurance), Phrase("Admiral", .insurance, exactCase: true),
        Phrase("AXA", .insurance), Phrase("Bupa", .insurance), Phrase("Geico", .insurance), Phrase("State Farm", .insurance),
        Phrase("Allstate", .insurance), Phrase("Progressive", .insurance, exactCase: true), Phrase("Allianz", .insurance),
        Phrase("Fidelidade", .insurance), Phrase("Tranquilidade", .insurance), Phrase("Generali", .insurance),
        Phrase("Ageas", .insurance), Phrase("Liberty Seguros", .insurance),
        // Health
        Phrase("Boots", .health, exactCase: true), Phrase("Superdrug", .health), Phrase("Lloyds Pharmacy", .health),
        Phrase("LloydsPharmacy", .health), Phrase("Specsavers", .health), Phrase("Vision Express", .health),
        Phrase("CVS", .health), Phrase("Walgreens", .health), Phrase("Rite Aid", .health),
        Phrase("Wells", .health, exactCase: true), Phrase("CUF", .health), Phrase("Lusíadas", .health),
        Phrase("Hospital da Luz", .health), Phrase("Multicare", .health), Phrase("Médis", .health),
        // Education
        Phrase("Coursera", .education), Phrase("Udemy", .education), Phrase("Duolingo", .education),
        Phrase("Skillshare", .education),
        // Leisure
        Phrase("Odeon", .leisure), Phrase("Vue", .leisure), Phrase("Cineworld", .leisure),
        Phrase("Picturehouse", .leisure), Phrase("AMC", .leisure, exactCase: true), Phrase("Regal", .leisure, exactCase: true),
        Phrase("Ticketmaster", .leisure), Phrase("Eventbrite", .leisure), Phrase("StubHub", .leisure),
        Phrase("See Tickets", .leisure), Phrase("Airbnb", .leisure), Phrase("Expedia", .leisure),
        Phrase("Steam", .leisure, exactCase: true), Phrase("PlayStation", .leisure), Phrase("PlayStation Store", .leisure),
        Phrase("Nintendo", .leisure), Phrase("Ticketline", .leisure), Phrase("Blueticket", .leisure),
        Phrase("NOS Cinemas", .leisure), Phrase("Cinema City", .leisure), Phrase("UCI", .leisure),
        Phrase("Gulbenkian", .leisure),
        // Shopping
        Phrase("Amazon", .shopping), Phrase("eBay", .shopping), Phrase("Etsy", .shopping), Phrase("Argos", .shopping),
        Phrase("Currys", .shopping), Phrase("John Lewis", .shopping), Phrase("Primark", .shopping),
        Phrase("H&M", .shopping), Phrase("Zara", .shopping), Phrase("Uniqlo", .shopping), Phrase("TK Maxx", .shopping),
        Phrase("TJ Maxx", .shopping), Phrase("ASOS", .shopping), Phrase("Boohoo", .shopping),
        Phrase("JD Sports", .shopping), Phrase("Sports Direct", .shopping), Phrase("Decathlon", .shopping),
        Phrase("IKEA", .shopping), Phrase("B&Q", .shopping), Phrase("Homebase", .shopping), Phrase("Wilko", .shopping),
        Phrase("Home Depot", .shopping), Phrase("Lowe's", .shopping), Phrase("Lowes", .shopping),
        Phrase("Best Buy", .shopping), Phrase("Apple Store", .shopping), Phrase("Target", .shopping, exactCase: true),
        Phrase("Macy's", .shopping), Phrase("Macys", .shopping), Phrase("Nordstrom", .shopping),
        Phrase("Old Navy", .shopping), Phrase("Gap", .shopping, exactCase: true), Phrase("Nike", .shopping),
        Phrase("Adidas", .shopping), Phrase("Foot Locker", .shopping), Phrase("Sephora", .shopping),
        Phrase("Ulta", .shopping), Phrase("Lush", .shopping, exactCase: true), Phrase("Waterstones", .shopping),
        Phrase("WHSmith", .shopping), Phrase("WH Smith", .shopping), Phrase("Barnes & Noble", .shopping),
        Phrase("Barnes and Noble", .shopping), Phrase("Shein", .shopping), Phrase("Temu", .shopping),
        Phrase("AliExpress", .shopping), Phrase("Fnac", .shopping), Phrase("Worten", .shopping),
        Phrase("El Corte Inglés", .shopping), Phrase("Leroy Merlin", .shopping), Phrase("Sport Zone", .shopping),
        Phrase("Mango", .shopping, exactCase: true), Phrase("Pull&Bear", .shopping), Phrase("Bershka", .shopping),
        Phrase("Stradivarius", .shopping), Phrase("Radio Popular", .shopping), Phrase("MediaMarkt", .shopping),
        Phrase("Bertrand", .shopping), Phrase("Wook", .shopping),
        // Subscriptions
        Phrase("Netflix", .subscriptions), Phrase("Spotify", .subscriptions), Phrase("Disney+", .subscriptions),
        Phrase("Disney Plus", .subscriptions), Phrase("Disney", .subscriptions), Phrase("HBO Max", .subscriptions),
        Phrase("HBO", .subscriptions), Phrase("Hulu", .subscriptions), Phrase("Peacock", .subscriptions, exactCase: true),
        Phrase("Paramount+", .subscriptions), Phrase("Paramount Plus", .subscriptions),
        Phrase("Prime Video", .subscriptions), Phrase("Amazon Prime", .subscriptions),
        Phrase("YouTube Premium", .subscriptions), Phrase("YouTube Music", .subscriptions),
        Phrase("iCloud", .subscriptions), Phrase("Apple Music", .subscriptions), Phrase("Apple TV", .subscriptions),
        Phrase("Apple One", .subscriptions), Phrase("Audible", .subscriptions), Phrase("Patreon", .subscriptions),
        Phrase("Xbox Game Pass", .subscriptions), Phrase("Game Pass", .subscriptions),
        Phrase("PlayStation Plus", .subscriptions), Phrase("Now TV", .subscriptions, exactCase: true),
        Phrase("Crunchyroll", .subscriptions), Phrase("Dropbox", .subscriptions), Phrase("Google One", .subscriptions),
        Phrase("PureGym", .subscriptions), Phrase("Pure Gym", .subscriptions), Phrase("The Gym Group", .subscriptions),
        Phrase("Gym Group", .subscriptions), Phrase("Planet Fitness", .subscriptions),
        Phrase("Anytime Fitness", .subscriptions), Phrase("Equinox", .subscriptions), Phrase("David Lloyd", .subscriptions),
        Phrase("Holmes Place", .subscriptions), Phrase("Solinca", .subscriptions), Phrase("Fitness Hut", .subscriptions),
        Phrase("Go Fit", .subscriptions, exactCase: true),
    ]

    // MARK: Category words

    /// Category names, as the app shows them in English (not a guess), and keywords (a guess).
    static let categoryWords: [Phrase<CategoryMeaning>] = {
        let names: [(String, CategoryHint)] = [
            ("groceries", .groceries), ("eating out", .restaurants), ("fuel", .fuel),
            ("transport", .transport), ("tolls", .tolls), ("rent", .housing), ("mortgage", .housing),
            ("service charge", .condominium), ("service charges", .condominium),
            ("utilities", .utilities), ("phone and internet", .telecom), ("phone & internet", .telecom),
            ("insurance", .insurance), ("health", .health), ("education", .education),
            ("leisure", .leisure), ("shopping", .shopping), ("subscriptions", .subscriptions),
            ("other expenses", .otherExpense), ("salary", .salary), ("freelance", .freelance),
            ("benefits", .allowances), ("allowance", .pocketMoney), ("grant", .grant),
            ("pension", .pension), ("other income", .otherIncome),
        ]
        let keywords: [(String, CategoryHint)] = [
            // Groceries
            ("grocery", .groceries), ("grocery shopping", .groceries), ("food shopping", .groceries),
            ("food shop", .groceries), ("weekly shop", .groceries), ("big shop", .groceries),
            ("supermarket", .groceries), ("corner shop", .groceries), ("convenience store", .groceries),
            ("butcher", .groceries), ("butcher's", .groceries), ("fishmonger", .groceries),
            ("greengrocer", .groceries), ("market", .groceries), ("bread", .groceries), ("milk", .groceries),
            ("pint of milk", .groceries), ("fruit", .groceries), ("veg", .groceries),
            ("vegetables", .groceries), ("eggs", .groceries),
            // Eating out
            ("restaurant", .restaurants), ("restaurants", .restaurants), ("dinner", .restaurants),
            ("lunch", .restaurants), ("breakfast", .restaurants), ("brunch", .restaurants),
            ("takeaway", .restaurants), ("take-away", .restaurants), ("takeout", .restaurants),
            ("take-out", .restaurants), ("coffee", .restaurants), ("coffees", .restaurants),
            ("latte", .restaurants), ("cappuccino", .restaurants), ("espresso", .restaurants),
            ("cup of tea", .restaurants), ("cafe", .restaurants), ("coffee shop", .restaurants),
            ("bakery", .restaurants), ("pastry", .restaurants), ("pastries", .restaurants),
            ("cake", .restaurants), ("croissant", .restaurants), ("sandwich", .restaurants),
            ("sandwiches", .restaurants), ("meal deal", .restaurants), ("meal", .restaurants),
            ("meals", .restaurants), ("snack", .restaurants), ("snacks", .restaurants),
            ("pizza", .restaurants), ("burger", .restaurants), ("burgers", .restaurants),
            ("sushi", .restaurants), ("kebab", .restaurants), ("curry", .restaurants),
            ("fish and chips", .restaurants), ("chippy", .restaurants), ("noodles", .restaurants),
            ("ramen", .restaurants), ("tacos", .restaurants), ("ice cream", .restaurants),
            ("doughnut", .restaurants), ("donut", .restaurants), ("bagel", .restaurants),
            ("beer", .restaurants), ("beers", .restaurants), ("pint", .restaurants), ("pints", .restaurants),
            // Fuel
            ("petrol", .fuel), ("diesel", .fuel), ("gas", .fuel), ("gasoline", .fuel), ("unleaded", .fuel),
            ("gas station", .fuel), ("petrol station", .fuel), ("filling station", .fuel),
            ("filled up", .fuel), ("fill up", .fuel), ("full tank", .fuel), ("tank of gas", .fuel),
            ("EV charging", .fuel), ("charging the car", .fuel),
            // Transport
            ("taxi", .transport), ("cab", .transport), ("train", .transport), ("trains", .transport),
            ("bus", .transport), ("coach", .transport), ("tube", .transport), ("underground", .transport),
            ("metro", .transport), ("subway", .transport), ("tram", .transport), ("ferry", .transport),
            ("parking", .transport), ("car park", .transport), ("parking meter", .transport),
            ("scooter", .transport), ("flight", .transport), ("flights", .transport), ("plane", .transport),
            ("plane ticket", .transport), ("train ticket", .transport), ("train tickets", .transport),
            ("bus ticket", .transport), ("bus fare", .transport), ("fare", .transport), ("fares", .transport),
            ("railcard", .transport), ("travelcard", .transport), ("travel card", .transport),
            ("season ticket", .transport), ("Oyster card", .transport),
            // Tolls
            ("toll", .tolls), ("toll road", .tolls), ("bridge toll", .tolls), ("congestion charge", .tolls),
            // Rent/Mortgage
            ("council tax", .housing), ("property tax", .housing), ("landlord", .housing),
            // Service charges
            ("HOA", .condominium), ("HOA fees", .condominium), ("condo fees", .condominium),
            ("ground rent", .condominium),
            // Utilities
            ("electricity", .utilities), ("electric bill", .utilities), ("electricity bill", .utilities),
            ("power bill", .utilities), ("energy bill", .utilities), ("gas bill", .utilities),
            ("water bill", .utilities), ("heating", .utilities), ("gas and electric", .utilities),
            ("gas and electricity", .utilities),
            // Phone & internet
            ("internet", .telecom), ("broadband", .telecom), ("wifi", .telecom), ("wi-fi", .telecom),
            ("phone bill", .telecom), ("mobile bill", .telecom), ("cell phone bill", .telecom),
            ("phone plan", .telecom), ("mobile plan", .telecom), ("data plan", .telecom),
            ("phone top-up", .telecom), ("phone top up", .telecom), ("mobile top-up", .telecom),
            ("landline", .telecom),
            // Insurance
            ("car insurance", .insurance), ("home insurance", .insurance), ("contents insurance", .insurance),
            ("travel insurance", .insurance), ("life insurance", .insurance), ("pet insurance", .insurance),
            ("health insurance", .insurance),
            // Health
            ("pharmacy", .health), ("chemist", .health), ("chemist's", .health), ("doctor", .health),
            ("doctor's", .health), ("GP", .health), ("dentist", .health), ("dentist's", .health),
            ("hospital", .health), ("clinic", .health), ("prescription", .health), ("prescriptions", .health),
            ("medicine", .health), ("medicines", .health), ("medication", .health), ("physio", .health),
            ("physiotherapy", .health), ("therapy", .health), ("therapist", .health), ("counselling", .health),
            ("counseling", .health), ("glasses", .health), ("contact lenses", .health), ("optician", .health),
            ("optician's", .health), ("opticians", .health), ("eye test", .health), ("vitamins", .health),
            ("blood test", .health),
            // Education
            ("school", .education), ("school fees", .education), ("tuition", .education),
            ("tuition fees", .education), ("nursery", .education), ("daycare", .education),
            ("day care", .education), ("childcare", .education), ("course", .education),
            ("college", .education), ("university", .education), ("uni", .education),
            ("textbooks", .education), ("school supplies", .education), ("tutor", .education),
            ("tutoring", .education), ("lessons", .education), ("driving lessons", .education),
            // Leisure
            ("cinema", .leisure), ("movies", .leisure), ("movie", .leisure), ("film", .leisure),
            ("theatre", .leisure), ("theater", .leisure), ("museum", .leisure), ("concert", .leisure),
            ("gig", .leisure), ("festival", .leisure), ("football", .leisure), ("football match", .leisure),
            ("bowling", .leisure), ("drinks", .leisure), ("bar", .leisure), ("pub", .leisure),
            ("club", .leisure), ("nightclub", .leisure), ("hotel", .leisure), ("holiday", .leisure),
            ("holidays", .leisure), ("vacation", .leisure), ("trip", .leisure), ("tickets", .leisure),
            ("day out", .leisure), ("night out", .leisure), ("zoo", .leisure), ("theme park", .leisure),
            ("golf", .leisure), ("spa", .leisure), ("karaoke", .leisure), ("escape room", .leisure),
            ("game", .leisure), ("games", .leisure), ("video game", .leisure),
            // Shopping
            ("clothes", .shopping), ("clothing", .shopping), ("shoes", .shopping), ("trainers", .shopping),
            ("sneakers", .shopping), ("jeans", .shopping), ("shirt", .shopping), ("t-shirt", .shopping),
            ("jacket", .shopping), ("dress", .shopping), ("shop", .shopping), ("store", .shopping),
            ("present", .shopping), ("gift", .shopping), ("birthday present", .shopping), ("card", .shopping),
            ("birthday card", .shopping), ("book", .shopping), ("books", .shopping), ("toys", .shopping),
            ("haircut", .shopping), ("hairdresser", .shopping), ("hairdresser's", .shopping),
            ("barber", .shopping), ("barber's", .shopping), ("perfume", .shopping), ("makeup", .shopping),
            ("cosmetics", .shopping), ("furniture", .shopping), ("decor", .shopping),
            ("electronics", .shopping), ("headphones", .shopping), ("laptop", .shopping),
            ("homeware", .shopping),
            // Subscriptions
            ("subscription", .subscriptions), ("membership", .subscriptions), ("gym", .subscriptions),
            ("gym membership", .subscriptions), ("monthly fee", .subscriptions), ("streaming", .subscriptions),
            ("dues", .subscriptions), ("membership fee", .subscriptions),
            // Other expenses
            ("miscellaneous", .otherExpense), ("misc", .otherExpense),
            // Income
            ("wages", .salary), ("wage", .salary), ("paycheck", .salary), ("paycheque", .salary),
            ("pay", .salary), ("payslip", .salary), ("bonus", .salary), ("work", .salary), ("job", .salary),
            ("day job", .salary),
            ("freelancing", .freelance), ("freelance work", .freelance), ("side gig", .freelance),
            ("side hustle", .freelance), ("gig work", .freelance), ("consulting", .freelance),
            ("client", .freelance), ("clients", .freelance), ("project", .freelance), ("invoice", .freelance),
            ("commission", .freelance),
            ("child benefit", .allowances), ("universal credit", .allowances),
            ("unemployment benefit", .allowances),
            ("pocket money", .pocketMoney),
            ("scholarship", .grant), ("bursary", .grant), ("stipend", .grant),
            ("state pension", .pension),
            ("refund", .otherIncome), ("rebate", .otherIncome), ("tax refund", .otherIncome),
            ("tax rebate", .otherIncome), ("cashback", .otherIncome), ("cash back", .otherIncome),
            ("reimbursement", .otherIncome), ("gift", .otherIncome), ("present", .otherIncome),
            ("sold", .otherIncome), ("sale", .otherIncome), ("interest", .otherIncome),
            ("dividend", .otherIncome), ("dividends", .otherIncome), ("winnings", .otherIncome),
            ("lottery", .otherIncome), ("Vinted", .otherIncome), ("eBay", .otherIncome),
            ("Depop", .otherIncome), ("Gumtree", .otherIncome), ("OLX", .otherIncome),
            ("Craigslist", .otherIncome), ("Facebook Marketplace", .otherIncome),
        ]
        return names.map { Phrase($0.0, CategoryMeaning(category: $0.1, source: .name)) }
            + keywords.map { Phrase($0.0, CategoryMeaning(category: $0.1, source: .keyword)) }
    }()

    // MARK: Dates

    /// Words about days that say nothing about what the money was for.
    static let dateWords: Set<String> = [
        "today", "yesterday", "tonight", "ago", "day", "days", "week", "weeks", "last", "past",
        "this", "before", "morning", "afternoon", "evening", "night", "earlier", "lunchtime",
        "january", "february", "march", "april", "may", "june", "july", "august", "september",
        "october", "november", "december", "jan", "feb", "mar", "apr", "jun", "jul", "aug", "sep",
        "sept", "oct", "nov", "dec", "am", "pm", "o'clock", "oclock",
    ]

    static let abbreviations: Set<String> = ["mr", "mrs", "ms", "dr", "st", "jr", "sr", "prof", "mt", "co", "ltd", "inc", "vs"]

    static let weekdays: [String: Int] = [
        "sunday": 1, "monday": 2, "tuesday": 3, "wednesday": 4, "thursday": 5, "friday": 6, "saturday": 7,
    ]

    static let months: [String: Int] = [
        "january": 1, "february": 2, "march": 3, "april": 4, "may": 5, "june": 6, "july": 7,
        "august": 8, "september": 9, "october": 10, "november": 11, "december": 12,
        "jan": 1, "feb": 2, "mar": 3, "apr": 4, "jun": 6, "jul": 7, "aug": 8, "sep": 9, "sept": 9,
        "oct": 10, "nov": 11, "dec": 12,
    ]

    /// Parts of the day, which do not change the date ("in the evening"), and those that set it.
    static let timeOfDayPhrases: [Phrase<Int?>] = [
        Phrase("this morning", 0), Phrase("this afternoon", 0), Phrase("this evening", 0),
        Phrase("tonight", 0), Phrase("earlier today", 0), Phrase("last night", 1),
        Phrase("the day before yesterday", 2), Phrase("day before yesterday", 2),
        Phrase("in the morning", nil), Phrase("in the afternoon", nil), Phrase("in the evening", nil),
        Phrase("at night", nil), Phrase("at lunchtime", nil), Phrase("morning", nil),
        Phrase("afternoon", nil), Phrase("evening", nil),
    ]

    /// The merchants whose names hold number words ("Five Guys", "One Stop"): the tokenizer keeps
    /// those words as words.
    static let numberNamedMerchants: [Phrase<CategoryHint>] = merchants.filter { phrase in
        phrase.words.contains { word in
            EnglishNumberWords.units[word] != nil || EnglishNumberWords.teens[word] != nil
                || EnglishNumberWords.tens[word] != nil || EnglishNumberWords.hyphenated(word) != nil
                || ["hundred", "thousand", "fiver", "tenner"].contains(word)
        }
    }
}

extension Vocabulary {
    /// English, British and American.
    static let english = Vocabulary(
        language: .english,
        expenseVerbs: [],
        weakExpenseVerbs: [],
        incomeVerbs: [],
        incomeWithMe: [],
        directionCues: PhraseMatcher(EnglishLexicon.directionCues),
        clearIncomeNouns: EnglishLexicon.clearIncomeNouns,
        incomeNouns: EnglishLexicon.incomeNouns,
        moneyVerbs: EnglishLexicon.moneyVerbs,
        wordsBeforeNumber: EnglishLexicon.wordsBeforeNumber,
        currencyWords: EnglishLexicon.currencyWords,
        currencyQualifiers: EnglishLexicon.currencyQualifiers,
        centWords: EnglishLexicon.centWords,
        centWordCurrencies: EnglishLexicon.centWordCurrencies,
        halfWords: [],
        thousandWords: EnglishLexicon.thousandWords,
        wordsAfterMoney: EnglishLexicon.wordsAfterMoney,
        wordsBeforeDescription: [],
        countNouns: EnglishLexicon.countNouns,
        clauseBreakWords: EnglishLexicon.clauseBreakWords,
        verbCompanions: EnglishLexicon.verbCompanions,
        edgeWords: EnglishLexicon.edgeWords,
        fillerWords: EnglishLexicon.fillerWords,
        dateWords: EnglishLexicon.dateWords,
        paymentLeadWords: EnglishLexicon.paymentLeadWords,
        abbreviations: EnglishLexicon.abbreviations,
        titleLocale: Locale(identifier: "en_GB"),
        payment: PhraseMatcher(EnglishLexicon.paymentPhrases),
        merchants: PhraseMatcher(EnglishLexicon.merchants, allowsPossessive: true),
        numberNamedMerchants: PhraseMatcher(EnglishLexicon.numberNamedMerchants),
        categories: PhraseMatcher(EnglishLexicon.categoryWords),
        timeOfDay: PhraseMatcher(EnglishLexicon.timeOfDayPhrases),
        fillers: PhraseMatcher(EnglishLexicon.fillerPhrases),
        weekdays: EnglishLexicon.weekdays,
        months: EnglishLexicon.months
    )
}
