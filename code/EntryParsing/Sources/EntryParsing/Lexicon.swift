import Foundation

/// A phrase to look for in a sentence, with what it means.
struct Phrase<Value: Sendable>: Sendable {
    /// The folded words, such as ["pingo", "doce"].
    let words: [String]
    let value: Value
    /// When set, the phrase only matches when written exactly so, such as "NOS" (the operator)
    /// rather than "nos" (the preposition).
    let exactText: String?
    /// How it is written in the app, such as "Pingo Doce".
    let display: String

    init(_ text: String, _ value: Value, exactCase: Bool = false) {
        self.words = Tokenizer.phraseWords(text)
        self.value = value
        self.exactText = exactCase ? text : nil
        self.display = text
    }
}

/// Where a category guess comes from; a category's own name is not a guess.
enum CategorySource: Int, Sendable, Comparable {
    case keyword = 0
    case merchant = 1
    case name = 2

    static func < (lhs: CategorySource, rhs: CategorySource) -> Bool {
        lhs.rawValue < rhs.rawValue
    }
}

struct CategoryMeaning: Sendable {
    let category: CategoryHint
    let source: CategorySource
}

/// The Portuguese words the parser knows: verbs, payment methods, merchants, category keywords,
/// dates and the small words it trims from titles.
enum PortugueseLexicon {
    // MARK: Direction

    /// Verbs that mean money went out.
    static let expenseVerbs: Set<String> = [
        "gastei", "gastamos", "gastou", "gastaram", "gasto", "paguei", "pagamos", "pagou",
        "comprei", "compramos", "comprou", "custou", "custaram", "foram", "foi", "dei", "demos",
        "almocei", "jantei", "lanchei", "abasteci", "atestei", "meti", "transferi", "enviei",
        "mandei", "despesa", "despesas",
    ]

    /// The copulas among ``expenseVerbs``: they read as spending ("foram 15 euros de jantar")
    /// only when nothing else in the clause gives the direction. Any other verb, or a clear
    /// income noun ("o ordenado foi 1480 euros"), wins over them.
    static let weakExpenseVerbs: Set<String> = ["foi", "foram"]

    /// Income nouns clear enough to outweigh "foi" or "foram". "Entrada" is not one: "a entrada
    /// foi 10 euros" is a ticket.
    static let clearIncomeNouns: Set<String> = ["ordenado", "salario", "vencimento", "subsidio", "reembolso"]

    /// Verbs that mean money came in.
    static let incomeVerbs: Set<String> = [
        "recebi", "recebemos", "recebeu", "receberam", "ganhei", "ganhamos", "entrou", "entraram",
        "caiu", "cairam", "vendi", "vendemos", "pagaram-me", "pagou-me", "deu-me", "deram-me",
        "transferiu-me", "transferiram-me", "enviou-me", "enviaram-me", "mandou-me",
        "mandaram-me", "devolveu-me", "devolveram-me", "reembolsaram-me", "reembolsou-me",
        "recebido", "recebida",
    ]

    /// Verbs that become income with "me" next to them ("deram me", "me pagou").
    static let incomeWithMe: Set<String> = [
        "pagaram", "pagou", "deu", "deram", "transferiu", "transferiram", "enviou", "enviaram",
        "mandou", "mandaram", "devolveu", "devolveram", "reembolsou", "reembolsaram",
    ]

    /// Words before a number that make it money even without "euros": "paguei 15".
    static let moneyVerbs: Set<String> = expenseVerbs.union(incomeVerbs).union([
        "custa", "sao", "deu", "deram", "pagaram", "fica", "ficou", "total",
    ])

    /// Words that may sit between a money verb and its number: "recebi uns 120", "custou cerca
    /// de 20".
    static let wordsBeforeNumber: Set<String> = [
        "uns", "umas", "cerca", "de", "aproximadamente", "mais", "menos", "ou", "so", "apenas", "me",
    ]

    /// Words kept with the verb and amount after them when a clause is cut: "uns", "umas".
    static let verbCompanions: Set<String> = ["uns", "umas"]

    /// Words that say what the money was for, after "12 e 50": "no almoço", "do jantar",
    /// "por um café".
    static let wordsBeforeDescription: Set<String> = [
        "no", "na", "nos", "nas", "num", "numa", "do", "da", "dos", "das", "de", "em", "ao", "aos",
        "a", "as", "para", "pra", "pelo", "pela", "pelos", "pelas", "por", "com",
    ]

    // MARK: Money words

    /// Currency words after a number. "Paus" is slang for the local money; "libras" and
    /// "dólares" are the region's pound and dollar, else sterling and the US dollar. The English
    /// words come up when Portuguese people abroad talk about money there ("gastei 12 pounds no
    /// Tesco").
    static let currencyWords: [String: CurrencyMention] = [
        "euro": .code("EUR"), "euros": .code("EUR"), "eur": .code("EUR"), "paus": .local,
        "libra": .pound, "libras": .pound, "dolar": .dollar, "dolares": .dollar,
        "reais": .code("BRL"), "gbp": .code("GBP"), "usd": .code("USD"),
        "pound": .pound, "pounds": .pound, "quid": .pound, "dollar": .dollar, "dollars": .dollar,
        "buck": .dollar, "bucks": .dollar,
    ].merging(namedCurrencyWords) { first, _ in first }

    /// Build 9: other currencies by name, folded. Words that are also common Portuguese words
    /// («real», «peso», «leu», «dobra», «coroa») are listed only in the plural, or not at all, so
    /// titles keep them ("bilhete do Real Madrid").
    static let namedCurrencyWords: [String: CurrencyMention] = [
        // Where Portuguese is spoken.
        "kwanza": .code("AOA"), "kwanzas": .code("AOA"), "cuanza": .code("AOA"), "cuanzas": .code("AOA"),
        // Build 12: the owner's iPhone (pt-PT dictation) writes «gastei 50 kuanzas» (TestFlight 11).
        "kuanza": .code("AOA"), "kuanzas": .code("AOA"),
        "escudo": .code("CVE"), "escudos": .code("CVE"),
        "metical": .code("MZN"), "meticais": .code("MZN"),
        "dobras": .code("STN"),
        // Europe.
        "francos": CurrencyRules.francs, "coroas": CurrencyRules.crowns,
        "zloti": .code("PLN"), "zlotis": .code("PLN"), "zloty": .code("PLN"), "zlotys": .code("PLN"),
        "florim": .code("HUF"), "florins": .code("HUF"), "forint": .code("HUF"), "forints": .code("HUF"),
        "leus": .code("RON"), "lev": .code("BGN"), "levs": .code("BGN"),
        "lira": .code("TRY"), "liras": .code("TRY"),
        "hryvnia": .code("UAH"), "hryvnias": .code("UAH"), "grivna": .code("UAH"), "grivnas": .code("UAH"),
        "rublo": CurrencyRules.roubles, "rublos": CurrencyRules.roubles,
        // The rest of the world.
        "iene": .code("JPY"), "ienes": .code("JPY"), "yen": .code("JPY"), "yens": .code("JPY"),
        "yuan": .code("CNY"), "yuans": .code("CNY"), "renminbi": .code("CNY"),
        "won": .code("KRW"), "wons": .code("KRW"),
        "rand": .code("ZAR"), "rands": .code("ZAR"),
        "baht": .code("THB"), "bahts": .code("THB"),
        "shekel": .code("ILS"), "shekels": .code("ILS"),
        "ringgit": .code("MYR"), "ringgits": .code("MYR"),
        "dong": .code("VND"), "dongs": .code("VND"),
        "naira": .code("NGN"), "nairas": .code("NGN"),
        "rupiah": .code("IDR"), "rupiahs": .code("IDR"),
        "pesos": CurrencyRules.pesos, "rupias": CurrencyRules.rupees,
        "dinar": CurrencyRules.dinars, "dinares": CurrencyRules.dinars,
        "dirham": CurrencyRules.dirhams, "dirhams": CurrencyRules.dirhams, "dirhames": CurrencyRules.dirhams,
        "rial": CurrencyRules.riyals, "riais": CurrencyRules.riyals, "riyal": CurrencyRules.riyals, "riyals": CurrencyRules.riyals,
        "xelim": CurrencyRules.shillings, "xelins": CurrencyRules.shillings,
    ]

    /// The words after a currency word that say which currency it is, folded: «francos suíços»,
    /// «coroas suecas», «dólares canadianos». A qualifier of the only currency of its word
    /// («escudos cabo-verdianos») is read as part of the amount too.
    static let currencyQualifiers: [String: [String: String]] = CurrencyRules.qualifiers([
        (["francos", "franco"], CurrencyRules.spellings([
            (["suico", "suicos", "suica", "suicas"], "CHF"), (["cfa"], "XOF"),
        ])),
        (["coroas", "coroa"], CurrencyRules.spellings([
            (["sueca", "suecas"], "SEK"), (["norueguesa", "norueguesas"], "NOK"),
            (["dinamarquesa", "dinamarquesas"], "DKK"), (["checa", "checas"], "CZK"),
            (["islandesa", "islandesas"], "ISK"),
        ])),
        (["pesos", "peso"], CurrencyRules.spellings([
            (["mexicano", "mexicanos"], "MXN"), (["argentino", "argentinos"], "ARS"),
            (["chileno", "chilenos"], "CLP"), (["colombiano", "colombianos"], "COP"),
            (["uruguaio", "uruguaios"], "UYU"), (["filipino", "filipinos"], "PHP"),
            (["dominicano", "dominicanos"], "DOP"), (["cubano", "cubanos"], "CUP"),
        ])),
        (["rupias", "rupia"], CurrencyRules.spellings([
            (["indiana", "indianas"], "INR"), (["paquistanesa", "paquistanesas"], "PKR"),
            (["indonesia", "indonesias"], "IDR"), (["nepalesa", "nepalesas"], "NPR"),
            (["cingalesa", "cingalesas"], "LKR"), (["mauriciana", "mauricianas"], "MUR"),
        ])),
        (["dinares", "dinar"], CurrencyRules.spellings([
            (["tunisino", "tunisinos"], "TND"), (["argelino", "argelinos"], "DZD"),
            (["kuwaitiano", "kuwaitianos", "kuweitiano", "kuweitianos"], "KWD"),
            (["jordano", "jordanos"], "JOD"), (["servio", "servios"], "RSD"),
            (["iraquiano", "iraquianos"], "IQD"), (["libio", "libios"], "LYD"),
            (["bareinita", "bareinitas", "barenita", "barenitas"], "BHD"),
        ])),
        (["dirhams", "dirham", "dirhames"], CurrencyRules.spellings([
            (["marroquino", "marroquinos"], "MAD"),
            (["emiradense", "emiradenses", "emiratense", "emiratenses"], "AED"),
        ])),
        (["rublos", "rublo"], CurrencyRules.spellings([
            (["russo", "russos"], "RUB"), (["bielorrusso", "bielorrussos"], "BYN"),
        ])),
        (["riais", "rial", "riyals", "riyal"], CurrencyRules.spellings([
            (["saudita", "sauditas"], "SAR"), (["catariano", "catarianos", "qatariano", "qatarianos"], "QAR"),
            (["omanense", "omanenses"], "OMR"), (["iemenita", "iemenitas"], "YER"),
            (["iraniano", "iranianos"], "IRR"),
        ])),
        (["xelins", "xelim"], CurrencyRules.spellings([
            (["queniano", "quenianos"], "KES"), (["ugandes", "ugandeses"], "UGX"),
            (["tanzaniano", "tanzanianos"], "TZS"), (["somali", "somalis"], "SOS"),
        ])),
        (["dolares", "dolar"], CurrencyRules.spellings([
            (["americano", "americanos", "norte-americano", "norte-americanos",
              "estado-unidense", "estado-unidenses"], "USD"),
            (["canadiano", "canadianos", "canadense", "canadenses"], "CAD"),
            (["australiano", "australianos"], "AUD"), (["neozelandes", "neozelandeses"], "NZD"),
            (["singapuriano", "singapurianos"], "SGD"), (["jamaicano", "jamaicanos"], "JMD"),
            (["namibiano", "namibianos"], "NAD"), (["taiwanes", "taiwaneses"], "TWD"),
        ])),
        (["libras", "libra"], CurrencyRules.spellings([
            (["esterlina", "esterlinas", "inglesa", "inglesas", "britanica", "britanicas"], "GBP"),
            (["egipcia", "egipcias"], "EGP"), (["libanesa", "libanesas"], "LBP"),
        ])),
        (["escudos", "escudo"], ["cabo-verdiano": "CVE", "cabo-verdianos": "CVE", "caboverdiano": "CVE", "caboverdianos": "CVE"]),
        (["kwanzas", "kwanza", "kuanzas", "kuanza", "cuanzas", "cuanza"], ["angolano": "AOA", "angolanos": "AOA"]),
        (["meticais", "metical"], ["mocambicano": "MZN", "mocambicanos": "MZN"]),
        (["liras", "lira"], ["turca": "TRY", "turcas": "TRY"]),
        (["rands", "rand"], ["sul-africano": "ZAR", "sul-africanos": "ZAR"]),
        (["reais"], ["brasileiro": "BRL", "brasileiros": "BRL"]),
        (["ienes", "iene", "yen", "yens"], ["japones": "JPY", "japoneses": "JPY"]),
        (["yuans", "yuan"], ["chines": "CNY", "chineses": "CNY"]),
        (["wons", "won"], ["sul-coreano": "KRW", "sul-coreanos": "KRW"]),
        (["dobras"], ["santomense": "STN", "santomenses": "STN"]),
    ])

    static let centWords: Set<String> = ["centimo", "centimos", "cent", "cents", "pence", "penny"]
    /// The currency a minor-unit word names: "pence" is a pound's.
    static let centWordCurrencies: [String: CurrencyMention] = ["pence": .pound, "penny": .pound]
    static let halfWords: Set<String> = ["meio", "meia"]

    /// Words that may follow an amount of money ("15 do jantar"); a number followed by anything
    /// else counts things ("2 cafés").
    static let wordsAfterMoney: Set<String> = [
        "no", "na", "nos", "nas", "num", "numa", "do", "da", "dos", "das", "de", "em", "ao", "aos",
        "a", "as", "para", "pra", "pelo", "pela", "pelos", "pelas", "por", "com", "e", "ou",
        "mais", "depois", "hoje", "ontem", "anteontem", "so", "tambem", "ja", "que",
    ]

    // MARK: Clauses

    /// Words that start a new movement: "…, paguei 15 do jantar **e** recebi 120…".
    static let clauseBreakWords: Set<String> = ["e", "depois", "entao"]

    // MARK: Titles

    /// Small words trimmed from either end of a title.
    static let edgeWords: Set<String> = [
        "no", "na", "nos", "nas", "num", "numa", "em", "ao", "aos", "a", "as", "o", "os", "do",
        "da", "dos", "das", "de", "para", "pra", "pro", "pelo", "pela", "pelos", "pelas", "por",
        "um", "uma", "uns", "umas", "com", "e", "ou", "que", "mais", "la",
    ]

    /// Words that add nothing to a title.
    static let fillerWords: Set<String> = [
        "uns", "umas", "cerca", "aproximadamente", "tipo", "so", "apenas", "assim", "eu", "nos",
        "tambem", "ainda", "ja", "entao", "depois", "mais", "ou", "menos", "aí", "ai", "la",
    ]

    /// Multi-word fillers.
    static let fillerPhrases: [Phrase<Bool>] = [
        Phrase("mais ou menos", true),
        Phrase("cerca de", true),
        Phrase("à volta de", true),
        Phrase("por aí", true),
    ]

    // MARK: Payment methods

    static let paymentPhrases: [Phrase<PaymentMethodHint>] = [
        Phrase("MB WAY", .mbway), Phrase("MBWay", .mbway), Phrase("MB-Way", .mbway),
        Phrase("M B Way", .mbway), Phrase("em bê way", .mbway),
        Phrase("cartão refeição", .mealCard), Phrase("cartão de refeição", .mealCard),
        Phrase("cartão-refeição", .mealCard), Phrase("Edenred", .mealCard),
        Phrase("Coverflex", .mealCard), Phrase("Pluxee", .mealCard),
        Phrase("ticket restaurant", .mealCard),
        Phrase("débito direto", .directDebit), Phrase("débito directo", .directDebit),
        Phrase("débito automático", .directDebit),
        Phrase("cartão de crédito", .card), Phrase("cartão de débito", .card),
        Phrase("cartão", .card), Phrase("Visa", .card), Phrase("Mastercard", .card),
        Phrase("referência multibanco", .multibanco), Phrase("Multibanco", .multibanco),
        Phrase("ATM", .multibanco),
        Phrase("em numerário", .cash), Phrase("numerário", .cash), Phrase("em dinheiro", .cash),
        Phrase("dinheiro", .cash), Phrase("cash", .cash), Phrase("em notas", .cash),
        Phrase("trocos", .cash),
        Phrase("transferência bancária", .transfer), Phrase("por transferência", .transfer),
        Phrase("transferência", .transfer), Phrase("IBAN", .transfer),
        Phrase("Apple Pay", .applePay),
    ]

    /// Words that introduce a payment method ("com cartão", "por MB WAY"); trimmed with it.
    static let paymentLeadWords: Set<String> = [
        "com", "por", "em", "pelo", "pela", "no", "na", "de", "via", "o", "a", "usando",
    ]

    // MARK: Merchants

    /// Well-known merchants in Portugal, with their category.
    static let merchants: [Phrase<CategoryHint>] = [
        // Supermercado
        Phrase("Continente", .groceries), Phrase("Pingo Doce", .groceries),
        Phrase("Lidl", .groceries), Phrase("Mercadona", .groceries), Phrase("Aldi", .groceries),
        Phrase("Intermarché", .groceries), Phrase("Minipreço", .groceries),
        Phrase("Auchan", .groceries), Phrase("Spar", .groceries), Phrase("Meu Super", .groceries),
        Phrase("Froiz", .groceries), Phrase("Coviran", .groceries), Phrase("Recheio", .groceries),
        Phrase("Makro", .groceries), Phrase("Apolónia", .groceries), Phrase("Celeiro", .groceries),
        // Restauração
        Phrase("McDonald's", .restaurants), Phrase("McDonalds", .restaurants),
        Phrase("Mc Donalds", .restaurants), Phrase("Burger King", .restaurants),
        Phrase("KFC", .restaurants), Phrase("Telepizza", .restaurants),
        Phrase("Pizza Hut", .restaurants), Phrase("Domino's", .restaurants),
        Phrase("Starbucks", .restaurants), Phrase("H3", .restaurants),
        Phrase("Padaria Portuguesa", .restaurants), Phrase("Uber Eats", .restaurants),
        Phrase("Glovo", .restaurants), Phrase("Bolt Food", .restaurants),
        Phrase("Vitaminas", .restaurants), Phrase("Honorato", .restaurants),
        // Combustível
        Phrase("Galp", .fuel), Phrase("BP", .fuel), Phrase("Repsol", .fuel), Phrase("Cepsa", .fuel),
        Phrase("Moeve", .fuel), Phrase("Prio", .fuel), Phrase("Shell", .fuel),
        // Transportes
        Phrase("Uber", .transport), Phrase("Bolt", .transport), Phrase("CP", .transport),
        Phrase("Carris", .transport), Phrase("Metro de Lisboa", .transport),
        Phrase("Metro do Porto", .transport), Phrase("Fertagus", .transport),
        Phrase("Transtejo", .transport), Phrase("Flixbus", .transport),
        Phrase("Rede Expressos", .transport), Phrase("Free Now", .transport),
        Phrase("Cabify", .transport), Phrase("Navegante", .transport), Phrase("Andante", .transport),
        Phrase("TAP", .transport, exactCase: true), Phrase("Ryanair", .transport),
        Phrase("easyJet", .transport),
        // Portagens
        Phrase("Via Verde", .tolls), Phrase("Brisa", .tolls),
        // Luz/Água/Gás
        Phrase("EDP", .utilities), Phrase("EPAL", .utilities), Phrase("Endesa", .utilities),
        Phrase("Iberdrola", .utilities), Phrase("Goldenergy", .utilities),
        Phrase("Galp Energia", .utilities), Phrase("Lisboagás", .utilities),
        // Telecomunicações
        Phrase("MEO", .telecom), Phrase("NOS", .telecom, exactCase: true),
        Phrase("Vodafone", .telecom), Phrase("Digi", .telecom), Phrase("Nowo", .telecom),
        Phrase("Uzo", .telecom),
        // Seguros
        Phrase("Fidelidade", .insurance), Phrase("Allianz", .insurance),
        Phrase("Tranquilidade", .insurance), Phrase("Generali", .insurance),
        Phrase("Ageas", .insurance), Phrase("Liberty Seguros", .insurance),
        // Saúde
        Phrase("Wells", .health), Phrase("CUF", .health), Phrase("Lusíadas", .health),
        Phrase("Hospital da Luz", .health), Phrase("Multicare", .health), Phrase("Médis", .health),
        // Lazer
        Phrase("Ticketline", .leisure), Phrase("Blueticket", .leisure),
        Phrase("NOS Cinemas", .leisure), Phrase("Cinema City", .leisure), Phrase("UCI", .leisure),
        Phrase("Gulbenkian", .leisure),
        // Compras
        Phrase("Zara", .shopping), Phrase("Fnac", .shopping), Phrase("Worten", .shopping),
        Phrase("IKEA", .shopping), Phrase("Primark", .shopping), Phrase("H&M", .shopping),
        Phrase("Decathlon", .shopping), Phrase("Amazon", .shopping),
        Phrase("Leroy Merlin", .shopping), Phrase("Sport Zone", .shopping),
        Phrase("Mango", .shopping), Phrase("Pull&Bear", .shopping), Phrase("Bershka", .shopping),
        Phrase("Stradivarius", .shopping), Phrase("El Corte Inglés", .shopping),
        Phrase("Shein", .shopping), Phrase("Temu", .shopping), Phrase("AliExpress", .shopping),
        Phrase("Radio Popular", .shopping), Phrase("MediaMarkt", .shopping),
        Phrase("Bertrand", .shopping), Phrase("Wook", .shopping),
        // Assinaturas
        Phrase("Netflix", .subscriptions), Phrase("Spotify", .subscriptions),
        Phrase("Disney+", .subscriptions), Phrase("Disney", .subscriptions),
        Phrase("HBO Max", .subscriptions), Phrase("HBO", .subscriptions),
        Phrase("Prime Video", .subscriptions), Phrase("Amazon Prime", .subscriptions),
        Phrase("YouTube Premium", .subscriptions), Phrase("iCloud", .subscriptions),
        Phrase("Apple Music", .subscriptions), Phrase("Apple TV", .subscriptions),
        Phrase("Holmes Place", .subscriptions), Phrase("Solinca", .subscriptions),
        Phrase("Fitness Hut", .subscriptions), Phrase("Go Fit", .subscriptions),
    ]

    /// Well-known merchants in the United Kingdom and the United States, for Portuguese people who
    /// live or travel there ("gastei 12 libras no Tesco"). Only distinctive names: a name that is
    /// also a Portuguese word or surname ("Costa") is left out or matches only as written.
    static let merchantsAbroad: [Phrase<CategoryHint>] = [
        // Supermercado
        Phrase("Tesco", .groceries), Phrase("Tesco Express", .groceries), Phrase("Sainsbury's", .groceries),
        Phrase("Sainsburys", .groceries), Phrase("Sainsbury", .groceries), Phrase("Asda", .groceries),
        Phrase("Morrisons", .groceries), Phrase("Waitrose", .groceries), Phrase("Ocado", .groceries),
        Phrase("Co-op", .groceries), Phrase("M&S", .groceries), Phrase("Marks & Spencer", .groceries),
        Phrase("Londis", .groceries), Phrase("Whole Foods", .groceries), Phrase("Trader Joe's", .groceries),
        Phrase("Kroger", .groceries), Phrase("Safeway", .groceries), Phrase("Publix", .groceries),
        Phrase("Costco", .groceries), Phrase("Walmart", .groceries), Phrase("Instacart", .groceries),
        // Restauração
        Phrase("Pret", .restaurants), Phrase("Pret a Manger", .restaurants), Phrase("Greggs", .restaurants),
        Phrase("Costa Coffee", .restaurants), Phrase("Caffè Nero", .restaurants), Phrase("Nando's", .restaurants),
        Phrase("Nandos", .restaurants), Phrase("Wagamama", .restaurants), Phrase("Pizza Express", .restaurants),
        Phrase("Dominos", .restaurants), Phrase("Papa John's", .restaurants), Phrase("Five Guys", .restaurants),
        Phrase("Wetherspoons", .restaurants), Phrase("Deliveroo", .restaurants), Phrase("Just Eat", .restaurants),
        Phrase("DoorDash", .restaurants), Phrase("Chipotle", .restaurants), Phrase("Taco Bell", .restaurants),
        Phrase("Wendy's", .restaurants), Phrase("Dunkin", .restaurants), Phrase("Tim Hortons", .restaurants),
        Phrase("Krispy Kreme", .restaurants), Phrase("Subway", .restaurants, exactCase: true),
        // Combustível
        Phrase("Esso", .fuel), Phrase("Texaco", .fuel), Phrase("Chevron", .fuel), Phrase("Exxon", .fuel),
        Phrase("Sunoco", .fuel), Phrase("Valero", .fuel),
        // Transportes
        Phrase("Lyft", .transport), Phrase("TfL", .transport), Phrase("Trainline", .transport),
        Phrase("National Rail", .transport), Phrase("Eurostar", .transport), Phrase("Amtrak", .transport),
        Phrase("Greyhound", .transport), Phrase("Megabus", .transport), Phrase("National Express", .transport),
        Phrase("British Airways", .transport), Phrase("Jet2", .transport), Phrase("Wizz Air", .transport),
        // Luz/Água/Gás
        Phrase("British Gas", .utilities), Phrase("Octopus Energy", .utilities), Phrase("EDF", .utilities),
        Phrase("Thames Water", .utilities), Phrase("Scottish Power", .utilities), Phrase("Con Edison", .utilities),
        Phrase("PG&E", .utilities),
        // Telecomunicações
        Phrase("EE", .telecom, exactCase: true), Phrase("O2", .telecom), Phrase("Virgin Media", .telecom),
        Phrase("Sky", .telecom, exactCase: true), Phrase("BT", .telecom, exactCase: true),
        Phrase("giffgaff", .telecom), Phrase("Lebara", .telecom), Phrase("Lycamobile", .telecom),
        Phrase("Verizon", .telecom), Phrase("AT&T", .telecom), Phrase("T-Mobile", .telecom),
        Phrase("Comcast", .telecom), Phrase("Xfinity", .telecom),
        // Seguros
        Phrase("Aviva", .insurance), Phrase("Direct Line", .insurance), Phrase("AXA", .insurance),
        Phrase("Bupa", .insurance), Phrase("Geico", .insurance), Phrase("State Farm", .insurance),
        Phrase("Allstate", .insurance),
        // Saúde
        Phrase("Boots", .health, exactCase: true), Phrase("Superdrug", .health),
        Phrase("Lloyds Pharmacy", .health), Phrase("Specsavers", .health), Phrase("CVS", .health),
        Phrase("Walgreens", .health), Phrase("Rite Aid", .health),
        // Lazer
        Phrase("Odeon", .leisure), Phrase("Cineworld", .leisure), Phrase("Ticketmaster", .leisure),
        Phrase("Eventbrite", .leisure), Phrase("Airbnb", .leisure), Phrase("Expedia", .leisure),
        Phrase("PlayStation", .leisure), Phrase("Nintendo", .leisure),
        // Compras
        Phrase("eBay", .shopping), Phrase("Etsy", .shopping), Phrase("Argos", .shopping),
        Phrase("Currys", .shopping), Phrase("John Lewis", .shopping), Phrase("Uniqlo", .shopping),
        Phrase("TK Maxx", .shopping), Phrase("TJ Maxx", .shopping), Phrase("ASOS", .shopping),
        Phrase("JD Sports", .shopping), Phrase("Sports Direct", .shopping), Phrase("B&Q", .shopping),
        Phrase("Home Depot", .shopping), Phrase("Best Buy", .shopping), Phrase("Target", .shopping, exactCase: true),
        Phrase("Macy's", .shopping), Phrase("Nordstrom", .shopping), Phrase("Nike", .shopping),
        Phrase("Adidas", .shopping), Phrase("Sephora", .shopping), Phrase("Waterstones", .shopping),
        Phrase("WHSmith", .shopping),
        // Assinaturas
        Phrase("Hulu", .subscriptions), Phrase("Audible", .subscriptions), Phrase("Patreon", .subscriptions),
        Phrase("Dropbox", .subscriptions), Phrase("Disney Plus", .subscriptions), Phrase("Paramount+", .subscriptions),
        Phrase("PureGym", .subscriptions), Phrase("Planet Fitness", .subscriptions),
        Phrase("Anytime Fitness", .subscriptions), Phrase("David Lloyd", .subscriptions),
    ]

    // MARK: Category words

    /// Category names (not a guess) and keywords (a guess), by category.
    static let categoryWords: [Phrase<CategoryMeaning>] = {
        let names: [(String, CategoryHint)] = [
            ("supermercado", .groceries), ("restauração", .restaurants),
            ("combustível", .fuel), ("transportes", .transport), ("portagens", .tolls),
            ("renda", .housing), ("prestação", .housing), ("condomínio", .condominium),
            ("luz", .utilities), ("água", .utilities), ("gás", .utilities),
            ("telecomunicações", .telecom), ("seguros", .insurance), ("saúde", .health),
            ("educação", .education), ("lazer", .leisure), ("compras", .shopping),
            ("assinaturas", .subscriptions), ("outros", .otherExpense), ("outros", .otherIncome),
            ("ordenado", .salary), ("freelance", .freelance), ("subsídios", .allowances),
            // «Mesada» names only the category. «Bolsa» (also a handbag) and «pensão» (also a
            // guest house, or child maintenance) stay keywords, so they come back as guesses.
            ("mesada", .pocketMoney),
        ]
        let keywords: [(String, CategoryHint)] = [
            // Supermercado
            ("mercearia", .groceries), ("hipermercado", .groceries), ("minimercado", .groceries),
            ("mini mercado", .groceries), ("talho", .groceries), ("peixaria", .groceries),
            ("frutaria", .groceries), ("mercado", .groceries), ("pão", .groceries),
            ("leite", .groceries), ("fruta", .groceries), ("legumes", .groceries),
            ("compras do mês", .groceries), ("compras do supermercado", .groceries),
            ("compras para casa", .groceries),
            // Restauração
            ("restaurante", .restaurants), ("jantar", .restaurants), ("jantares", .restaurants),
            ("jantei", .restaurants), ("almoço", .restaurants), ("almoços", .restaurants),
            ("almocei", .restaurants), ("pequeno-almoço", .restaurants),
            ("pequeno almoço", .restaurants), ("lanche", .restaurants), ("lanchei", .restaurants),
            ("brunch", .restaurants), ("café", .restaurants), ("cafés", .restaurants),
            ("bica", .restaurants), ("bicas", .restaurants), ("pastelaria", .restaurants),
            ("padaria", .restaurants), ("tasca", .restaurants), ("taberna", .restaurants),
            ("cervejaria", .restaurants), ("marisqueira", .restaurants), ("sushi", .restaurants),
            ("pizza", .restaurants), ("pizzaria", .restaurants), ("hambúrguer", .restaurants),
            ("hamburgueria", .restaurants), ("francesinha", .restaurants),
            ("bifana", .restaurants), ("kebab", .restaurants), ("petiscos", .restaurants),
            ("take-away", .restaurants), ("takeaway", .restaurants), ("refeição", .restaurants),
            ("cerveja", .restaurants), ("cervejas", .restaurants), ("gelado", .restaurants),
            ("gelados", .restaurants), ("pastel de nata", .restaurants),
            ("pastéis de nata", .restaurants),
            // Combustível
            ("gasolina", .fuel), ("gasóleo", .fuel), ("diesel", .fuel), ("abastecer", .fuel),
            ("abasteci", .fuel), ("atestar", .fuel), ("atestei", .fuel),
            ("carregar o carro", .fuel),
            // Transportes
            ("transporte", .transport), ("táxi", .transport), ("comboio", .transport),
            ("autocarro", .transport), ("metro", .transport), ("elétrico", .transport),
            ("passe", .transport), ("estacionamento", .transport), ("parquímetro", .transport),
            ("trotinete", .transport), ("boleia", .transport), ("avião", .transport),
            ("voo", .transport), ("bilhete de comboio", .transport),
            ("bilhete de autocarro", .transport),
            // Portagens
            ("portagem", .tolls),
            // Renda/Prestação
            ("prestação da casa", .housing), ("crédito habitação", .housing),
            ("renda da casa", .housing),
            // Luz/Água/Gás
            ("eletricidade", .utilities), ("electricidade", .utilities),
            ("conta da luz", .utilities), ("conta da água", .utilities),
            ("conta do gás", .utilities), ("botija", .utilities),
            // Telecomunicações
            ("internet", .telecom), ("fibra", .telecom), ("tarifário", .telecom),
            ("carregamento do telemóvel", .telecom), ("conta do telemóvel", .telecom),
            // Seguros
            ("seguro", .insurance),
            // Saúde
            ("farmácia", .health), ("médico", .health), ("médica", .health),
            ("consulta", .health), ("dentista", .health), ("hospital", .health),
            ("clínica", .health), ("análises", .health), ("exames", .health),
            ("medicamentos", .health), ("remédios", .health), ("óculos", .health),
            ("lentes", .health), ("fisioterapia", .health), ("psicólogo", .health),
            ("psicóloga", .health), ("terapia", .health),
            // Educação
            ("escola", .education), ("propinas", .education), ("creche", .education),
            ("colégio", .education), ("curso", .education), ("explicações", .education),
            ("universidade", .education), ("faculdade", .education),
            ("material escolar", .education), ("livros escolares", .education),
            ("formação", .education),
            // Lazer
            ("cinema", .leisure), ("cinemas", .leisure), ("teatro", .leisure),
            ("museu", .leisure), ("concerto", .leisure), ("festival", .leisure),
            ("espetáculo", .leisure), ("jogo", .leisure), ("futebol", .leisure),
            ("bowling", .leisure), ("copos", .leisure), ("bar", .leisure),
            ("discoteca", .leisure), ("hotel", .leisure), ("férias", .leisure),
            ("viagem", .leisure), ("passeio", .leisure), ("bilhetes", .leisure),
            // Compras
            ("roupa", .shopping), ("sapatos", .shopping), ("ténis", .shopping),
            ("loja", .shopping), ("prenda", .shopping), ("presente", .shopping),
            ("livro", .shopping), ("livros", .shopping), ("brinquedos", .shopping),
            ("cabeleireiro", .shopping), ("barbeiro", .shopping), ("perfume", .shopping),
            ("móveis", .shopping), ("decoração", .shopping),
            // Assinaturas
            ("assinatura", .subscriptions), ("subscrição", .subscriptions),
            ("mensalidade", .subscriptions), ("ginásio", .subscriptions),
            ("quota", .subscriptions), ("quotas", .subscriptions), ("streaming", .subscriptions),
            // Entradas
            ("salário", .salary), ("vencimento", .salary), ("ordenados", .salary),
            ("freela", .freelance), ("biscate", .freelance), ("biscates", .freelance),
            ("trabalho extra", .freelance), ("trabalhos extra", .freelance),
            ("projeto", .freelance), ("projecto", .freelance), ("cliente", .freelance),
            ("subsídio", .allowances), ("subsídio de natal", .allowances),
            ("subsídio de férias", .allowances), ("abono", .allowances),
            ("abono de família", .allowances), ("subsídio de desemprego", .allowances),
            ("subsídio de doença", .allowances), ("subsídio parental", .allowances),
            ("semanada", .pocketMoney),
            ("bolsa", .grant), ("bolsa de estudo", .grant), ("bolsa de investigação", .grant),
            ("pensão", .pension), ("reforma", .pension), ("pensão de reforma", .pension),
            ("pensão de velhice", .pension), ("pensão de sobrevivência", .pension),
            // Child maintenance received is not a retirement pension: the longer phrase wins.
            ("pensão de alimentos", .otherIncome),
            ("reembolso", .otherIncome), ("devolução", .otherIncome), ("IRS", .otherIncome),
            ("prenda", .otherIncome), ("presente", .otherIncome), ("venda", .otherIncome),
            ("Vinted", .otherIncome), ("OLX", .otherIncome), ("juros", .otherIncome),
        ]
        return names.map { Phrase($0.0, CategoryMeaning(category: $0.1, source: .name)) }
            + keywords.map { Phrase($0.0, CategoryMeaning(category: $0.1, source: .keyword)) }
    }()

    /// Words that make a movement income even without a verb: "ordenado 1480".
    static let incomeNouns: Set<String> = [
        "ordenado", "salario", "vencimento", "subsidio", "reembolso", "entrada", "entradas",
        // Not «bolsa», which is also a handbag.
        "mesada", "pensao", "reforma",
    ]

    // MARK: Dates

    /// Words about days that say nothing about what the money was for.
    static let dateWords: Set<String> = [
        "hoje", "ontem", "anteontem", "antes", "ha", "dia", "dias", "semana", "semanas", "feira",
        "passada", "passado", "me",
    ]

    static let abbreviations: Set<String> = ["sr", "sra", "srs", "dr", "dra", "eng", "prof", "av", "sto", "sta", "s"]

    static let weekdays: [String: Int] = [
        "domingo": 1, "segunda": 2, "segunda-feira": 2, "terca": 3, "terca-feira": 3,
        "quarta": 4, "quarta-feira": 4, "quinta": 5, "quinta-feira": 5, "sexta": 6,
        "sexta-feira": 6, "sabado": 7,
    ]

    static let months: [String: Int] = [
        "janeiro": 1, "fevereiro": 2, "marco": 3, "abril": 4, "maio": 5, "junho": 6,
        "julho": 7, "agosto": 8, "setembro": 9, "outubro": 10, "novembro": 11, "dezembro": 12,
    ]

    /// Parts of the day, which do not change the date ("à noite"), and those that mean today.
    static let timeOfDayPhrases: [Phrase<Int?>] = [
        Phrase("esta manhã", 0), Phrase("esta tarde", 0), Phrase("esta noite", 0),
        Phrase("hoje de manhã", 0), Phrase("de manhã", nil), Phrase("à tarde", nil),
        Phrase("à noite", nil), Phrase("de madrugada", nil), Phrase("ao fim do dia", nil),
        Phrase("ao fim da tarde", nil),
    ]
}

extension Vocabulary {
    /// European Portuguese.
    static let portuguese = Vocabulary(
        language: .portuguese,
        expenseVerbs: PortugueseLexicon.expenseVerbs,
        weakExpenseVerbs: PortugueseLexicon.weakExpenseVerbs,
        incomeVerbs: PortugueseLexicon.incomeVerbs,
        incomeWithMe: PortugueseLexicon.incomeWithMe,
        directionCues: PhraseMatcher([]),
        clearIncomeNouns: PortugueseLexicon.clearIncomeNouns,
        incomeNouns: PortugueseLexicon.incomeNouns,
        moneyVerbs: PortugueseLexicon.moneyVerbs,
        wordsBeforeNumber: PortugueseLexicon.wordsBeforeNumber,
        currencyWords: PortugueseLexicon.currencyWords,
        currencyQualifiers: PortugueseLexicon.currencyQualifiers,
        centWords: PortugueseLexicon.centWords,
        centWordCurrencies: PortugueseLexicon.centWordCurrencies,
        halfWords: PortugueseLexicon.halfWords,
        thousandWords: [],
        wordsAfterMoney: PortugueseLexicon.wordsAfterMoney,
        wordsBeforeDescription: PortugueseLexicon.wordsBeforeDescription,
        countNouns: [],
        clauseBreakWords: PortugueseLexicon.clauseBreakWords,
        verbCompanions: PortugueseLexicon.verbCompanions,
        edgeWords: PortugueseLexicon.edgeWords,
        fillerWords: PortugueseLexicon.fillerWords,
        dateWords: PortugueseLexicon.dateWords,
        paymentLeadWords: PortugueseLexicon.paymentLeadWords,
        abbreviations: PortugueseLexicon.abbreviations,
        titleLocale: Locale(identifier: "pt_PT"),
        payment: PhraseMatcher(PortugueseLexicon.paymentPhrases),
        merchants: PhraseMatcher(PortugueseLexicon.merchants + PortugueseLexicon.merchantsAbroad),
        numberNamedMerchants: PhraseMatcher([]),
        categories: PhraseMatcher(PortugueseLexicon.categoryWords),
        timeOfDay: PhraseMatcher(PortugueseLexicon.timeOfDayPhrases),
        fillers: PhraseMatcher(PortugueseLexicon.fillerPhrases),
        weekdays: PortugueseLexicon.weekdays,
        months: PortugueseLexicon.months
    )
}
