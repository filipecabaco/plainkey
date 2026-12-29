#!/usr/bin/env elixir
# Rebuilds words/words-*.txt (run pack_words.swift after it): one word per line, most
# frequent first, and next-*.txt: a word, a tab and the words that often follow
# it. Needs a Mac: its spelling dictionary drops typos and foreign words, and
# says which words are names. Languages it lacks have `dictionaries: []`, and
# sentences to go by.
#
#   elixir scripts/build_wordlists.exs [output folder] [languages, such as pl,sv]
#
# To add a language: describe it below and list it in Language.swift. Then run
# build_pairs.exs and pack_words.swift.
#
# Sources (see words/README.md for the credits):
# https://github.com/rspeer/wordfreq, CC BY-SA 4.0
# https://github.com/hermitdave/FrequencyWords (OpenSubtitles 2018), CC BY-SA 4.0
# https://tatoeba.org sentences, CC BY 2.0 FR

Mix.install([{:req, "~> 0.7"}, {:msgpax, "~> 2.4"}])

defmodule WordLists do
  @out Path.expand("../KeyboardExtension/Resources", __DIR__)
  @words Path.expand("../words", __DIR__)
  @cache Path.join(System.tmp_dir!(), "plainkey-wordlists")
  @subtitles "https://raw.githubusercontent.com/hermitdave/FrequencyWords/master/content/2018"
  @tatoeba "https://downloads.tatoeba.org/exports/per_language"
  @wordfreq "https://raw.githubusercontent.com/rspeer/wordfreq/master/wordfreq/data"

  # `subtitles` is the weight of everyday speech against wordfreq's mix of web,
  # books, news and Twitter. The Portuguese subtitles are European, wordfreq is
  # mostly Brazilian.
  @languages %{
    "en" => %{limit: 30_000, subtitles: 0.4, dictionaries: ~w(en_US en_GB), tatoeba: "eng", letters: ~r/^[a-z]+$/},
    "pt" => %{limit: 40_000, subtitles: 0.5, dictionaries: ~w(pt_PT pt_BR), tatoeba: "por", letters: ~r/^[a-zàáâãçéêíóôõú]+$/u},
    "es" => %{limit: 40_000, subtitles: 0.4, dictionaries: ~w(es), tatoeba: "spa", letters: ~r/^[a-záéíñóúü]+$/u},
    "fr" => %{limit: 40_000, subtitles: 0.4, dictionaries: ~w(fr), tatoeba: "fra", letters: ~r/^[a-zàâæçèéêëîïôœùûü]+$/u},
    "de" => %{limit: 40_000, subtitles: 0.4, dictionaries: ~w(de), tatoeba: "deu", letters: ~r/^[a-zäöüß]+$/u},
    "it" => %{limit: 40_000, subtitles: 0.4, dictionaries: ~w(it), tatoeba: "ita", letters: ~r/^[a-zàèéìòù]+$/u},
    "nl" => %{limit: 40_000, subtitles: 0.4, dictionaries: ~w(nl), tatoeba: "nld", letters: ~r/^[a-zéèëïöü]+$/u},
    "cs" => %{limit: 60_000, subtitles: 0.4, dictionaries: [], tatoeba: "ces", letters: ~r/^[a-záčďéěíňóřšťúůýž]+$/u},
    "da" => %{limit: 40_000, subtitles: 0.4, dictionaries: ~w(da), tatoeba: "dan", wordfreq: "small_da", letters: ~r/^[a-zæøåé]+$/u},
    "fi" => %{limit: 60_000, subtitles: 0.4, dictionaries: [], tatoeba: "fin", letters: ~r/^[a-zäöå]+$/u},
    "hu" => %{limit: 60_000, subtitles: 0.4, dictionaries: [], tatoeba: "hun", wordfreq: "small_hu", letters: ~r/^[a-záéíóöőúüű]+$/u},
    "id" => %{limit: 40_000, subtitles: 0.4, dictionaries: [], tatoeba: "ind", wordfreq: "small_id", letters: ~r/^[a-z]+$/},
    "is" => %{limit: 40_000, subtitles: 0.4, dictionaries: [], tatoeba: "isl", wordfreq: "small_is", letters: ~r/^[a-záæðéíóöþúý]+$/u},
    "lt" => %{limit: 60_000, subtitles: 0.4, dictionaries: [], tatoeba: "lit", wordfreq: "small_lt", letters: ~r/^[a-ząčęėįšųūž]+$/u},
    "nb" => %{limit: 40_000, subtitles: 0.4, dictionaries: [], tatoeba: "nob", opensubtitles: "no", letters: ~r/^[a-zæøåéò]+$/u},
    "pl" => %{limit: 60_000, subtitles: 0.4, dictionaries: ~w(pl), tatoeba: "pol", letters: ~r/^[a-ząćęłńóśźż]+$/u},
    "ro" => %{limit: 40_000, subtitles: 0.4, dictionaries: [], tatoeba: "ron", wordfreq: "small_ro", letters: ~r/^[a-zăâîșț]+$/u},
    "sl" => %{limit: 60_000, subtitles: 0.4, dictionaries: [], tatoeba: "slv", wordfreq: "small_sl", letters: ~r/^[a-zčšž]+$/u},
    "sv" => %{limit: 40_000, subtitles: 0.4, dictionaries: ~w(sv), tatoeba: "swe", letters: ~r/^[a-zåäöé]+$/u},
    "tr" => %{limit: 60_000, subtitles: 0.4, dictionaries: ~w(tr), tatoeba: "tur", wordfreq: "small_tr", letters: ~r/^[a-zçğıöşüâîû]+$/u}
  }
  # Words the dictionary doesn't know are kept when this common: slang, brands.
  @slang_limit 6_000
  # A word this many times further down than in the other language isn't one of its own.
  @foreign 15

  # Subtitles overuse these; a keyboard shouldn't volunteer them.
  @blocked ~r/fuck|nigg(a|er)|fagg|cunt|slut|bitch|asshole|^(porn|porno|pornos|dildos?)$/u
  @blocked_in %{
    "en" => ~r/shit|^fags?$|^whor|^(cock|dick|pussy|tits|cum|jizz|blowjob)s?$|^retard(ed|s)?$/,
    "pt" => ~r/shit|^fags?$|^whor|^(cock|dick|pussy|tits|cum|jizz|blowjob)s?$|^retard(ed|s)?$|
             ^fod(a|as|e|em|er|am|eu|ido|idos|ida|idas|endo|ia)$|caralh|^merda|^put(a|as|o|os|inha|aria)$|^cabr(ão|ões|ona)$|^conas?$|paneleir|^maricas?$|^porras?$|^cuz(ão|ões)$|^[bB][uo]cetas?$|^pirocas?$|punhet|^viad(o|os|inho)$|^bichas?$|pornô|^sao$|^del$/ux,
    "es" => ~r/shit|^put(a|as|o|os|ada|adas|ita|itas)$|^hijoput|^mierda|^joder|^jod(e|en|ido|idos|ida|idas|iendo|as|an)$|^follar|^foll(a|as|ando|ado|en)$|^coño|^poll(a|as)$|^cabr(ón|on|ones|ona)$|^gilipollas?$|^maric(a|as|ón|on|ones)$|^zorras?$|^verga$|^ching|^pendej|^culer|^pajer/u,
    "fr" => ~r/shit|^put(e|es|ain|ains)$|^merd|^encul|^connard|^connass|^salop|^bite?s?$|^couilles?$|^baise[rsz]?$|^chatte$|^pédés?$|^nique|^niqu|^branl|^pouffiass|^nègres?$|^cons?$|^connes?$|^foutre$|^chier$|^bordel$|^cul$/u,
    "de" => ~r/shit|^scheiß|^scheiss|scheiße|^fick|gefickt|^arschl|^arsch$|^hure|hurensohn|^nutte|^fotze|^wichs|^schlampe|^schwuchtel|^neger|^votze|^titten$|^schwanz$|^missgeburt/u,
    "it" => ~r/shit|^cazz|^merd|^stronz|^vaffan|^fancul|^fottut|^fott|^puttan|^troi(a|e)$|^zoccol|^figa$|^fica$|^coglion|^froci|^incul|^minchia|^bastard|^culo$|^negr(o|i)$|^mignott|^pompin|^scop(are|ato|ata)$/u,
    "nl" => ~r/^shit|^klootz|^kut$|^kutw|^kank|^hoer|^neuk|geneukt|^lul$|^lullen$|^eikel|^flikker|^tering|^tyfus|^godver|^gvd|^neger|^slet|^pik$|^mongool|^verkracht|^tieten$|^trut/u,
    "cs" => ~r/^kurv|^píč|^pič|^kokot|^kund|^mrd|^šuk|^hovn|^prdel|^čurá|^zmrd|^děvk|^buzerant|jeb/u,
    "da" => ~r/^kneppe|^fisse|^pik$|^røvhul|^luder|^kusse|^neger|^perker/u,
    "fi" => ~r/^vitt|^perkel|^saatan|^paska|^kusipä|^huor|^mulkku|^kyrp|^pillu|^naida$|^neekeri|^homot/u,
    "hu" => ~r/basz|^kurv|^fasz|^pics|^pina|^geci|^szar$|^szaros|^seggfej|^buzi|^ribanc/u,
    "id" => ~r/^kontol|^memek|^ngentot|^entot|^bangsat|^pelacur|^jancuk|^bajingan|^lonte|^tai$/u,
    "is" => ~r/^ríð|^tuss|^hór|^fokk|^kunt|^píka/u,
    "lt" => ~r/^kurv|^šūd|^pist|^pyzd|^bybi|^kekš|^nachui/u,
    "nb" => ~r/^fitte|^kuk$|^kukk|^pikk|^hore|^knull|^neger|^ræv|^rævh/u,
    "pl" => ~r/kurw|^chuj|^huj|jeba|jebi|pierdol|pierdal|^pizd|^cip(a|ę|y|ka|ki)$|^dziwk|^suk(a|i|o|insyn.*)$|^gówn|^dup(a|ę|ek|ku|ie|y)$|^pedał|^skurw|^kutas/u,
    "ro" => ~r/^pul(a|ă|ii|e)$|^pizd|^fut|^căcat|^cacat|^curv|^muie|^târf|^tarf|^poponar/u,
    "sl" => ~r/^kurb|^kurc|^pizd|^jeb|^fuk|^sran|^drek|^peder|^prasic/u,
    "tr" => ~r/^sik(i|ti|er|me|iş|tir)|^amcı|^amın|^orospu|^göt|^yarra|^piç|^kahpe|^ibne/u,
    "sv" => ~r/^fitt|^kuk$|^kuken|^hora|^horor|^knull|^neger|^bög|^röv/u
  }

  # Words of their own without the apostrophe.
  @also_words ~w(its were well ill id wed shed shell hell lets)

  # The heroes of most example sentences.
  @heroes ~w(tom mary maria marie sami ziri mennad layla yanni john)
  # Better than the sentences' own, which are no chat.
  @next_in %{"en" => %{
    "" => "I The I'm", "*" => "the to and", "i" => "have am was", "i'm" => "not going sorry", "you" => "are can have",
    "he" => "is was has", "she" => "is was has", "we" => "are can have", "they" => "are were have", "it" => "is was will",
    "it's" => "a not the", "that" => "is was I", "this" => "is was one", "what" => "is are do", "how" => "are is much",
    "the" => "same first best", "a" => "little good lot", "to" => "be the get", "of" => "the course my", "in" => "the a my",
    "on" => "the my a", "for" => "the you a", "with" => "the you me", "and" => "I the then", "but" => "I it the",
    "is" => "a the not", "are" => "you we they", "was" => "a the just", "do" => "you it not", "don't" => "know have think",
    "can" => "you I we", "thank" => "you", "thanks" => "for so again", "good" => "morning luck night", "see" => "you the if",
    "let" => "me us him", "let's" => "go do see", "hello" => "there everyone how", "be" => "a there able", "will" => "be you have"
  }, "pt" => %{
    "" => "Eu Não O", "*" => "que de e", "eu" => "não sou estou", "não" => "sei é tenho", "o" => "que meu seu",
    "a" => "minha sua gente", "é" => "que uma o", "está" => "bem a tudo", "estou" => "a bem aqui", "que" => "é não o",
    "de" => "um que uma", "para" => "o a mim", "com" => "o a um", "um" => "pouco dia bom", "uma" => "coisa vez boa",
    "e" => "o a não", "se" => "não o quiseres", "tu" => "és estás não", "ele" => "é não está", "ela" => "é não está",
    "olá" => "bom tudo como", "bom" => "dia trabalho fim", "boa" => "tarde noite sorte", "tudo" => "bem o isso", "muito" => "obrigado bem bom",
    "obrigado" => "pela por e", "obrigada" => "pela por e", "como" => "estás é está", "por" => "favor isso causa", "já" => "não está estou",
    "vou" => "ter para fazer", "tenho" => "de que uma", "até" => "amanhã já logo", "mas" => "não o eu", "mais" => "tarde um uma",
    "no" => "meu dia caminho", "na" => "minha verdade tua"
  }}

  # Too short for the dictionary to judge.
  @short %{
    "en" => ~w(a i to is in we me he my on do no be so go if up at oh as an us or by am ok hi ah of it tv pm uh um mr dr ms vs ha ad id ex eh ow yo),
    "pt" => ~w(a o e é à um eu se do os em da as no na me ao te tu ou ir ti oh si ok vi ia ei ah às de cá és ar ai ui eh li ri má pá pó nó dó né tá lá há já só pé sé dá dê vê fé tv ré nu aí vá lê ó oi vó vô pô lã sã vã id ex dr),
    "es" => ~w(a al ah ay da de dé di dr e eh el él en es ex fe ha he id ir la le lo me mi mí ni no o oh ok os se sé si sí su te té ti tu tú tv u un va ve vi vs y ya yo),
    "fr" => ~w(a à ah ai an as au bu ça ce ci de dr du dû eh en es et eu ex hé il je la là le lu ma me ne né ni nu oh ok on or os ou où pu ri sa se si su ta te tu tv un va vs vu y),
    "de" => ~w(ab ah am an da dr du eh ei er es ex ha im in ja je na ob oh öl ok so tu tv um uh vs wo zu),
    "it" => ~w(a ad ah ai al ce ci da dà di dì do dr e è ed eh ex fa fu ha ho i il in io la là le li lì lo ma me mi ne né no o od oh ok sa se sé si sì so su te ti tu tv uh un va vi vs),
    "nl" => ~w(af ah al da de dr eh en er ex ga ha hé ho ie ik in is ja je me na nu of oh ok om op te tv u uh uw vs we ze zo)
  }
  # Capitals the dictionary can't tell.
  @spelled ~w(I TV OK USA UK FBI CIA NATO DVD CD PC GPS PDF NASA DNA HIV AIDS UN ONU SMS URL CEO GB MB iPhone iPad iOS Mac WhatsApp YouTube
              Facebook Instagram TikTok Google Twitter Netflix Spotify Uber LinkedIn Android Maria Paris Dr Mr Mrs Ms)
           |> Map.new(&{String.downcase(&1), &1})

  def run(args) do
    out = List.first(args) || @out
    only = if list = Enum.at(args, 1), do: String.split(list, ",")
    File.mkdir_p!(out)
    File.mkdir_p!(@cache)

    lists =
      @languages
      |> Enum.filter(fn {lang, _} -> only == nil or lang in ["en", "pt" | only] end)
      |> Task.async_stream(fn {lang, options} -> {lang, words(lang, options)} end, timeout: :infinity)
      |> Map.new(fn {:ok, list} -> list end)

    english = elem(lists["en"], 0) |> Enum.with_index(1) |> Enum.reverse() |> Map.new(fn {word, rank} -> {String.downcase(word), {word, rank}} end)
    portuguese = elem(lists["pt"], 0) |> Enum.with_index(1) |> Enum.reverse() |> Map.new(fn {word, rank} -> {String.downcase(word), {word, rank}} end)

    for {lang, {words, spelling}} <- lists, only == nil or lang in only do
      # The web is full of English, in every language's list.
      other = if lang == "en", do: portuguese, else: english

      words =
        words
        |> Enum.with_index(1)
        |> Enum.reject(fn {word, rank} -> foreign?(word, rank, other[String.downcase(word)], spelling) end)
        |> Enum.map(&elem(&1, 0))
        |> Enum.take(@languages[lang].limit)

      File.write!(Path.join(if(out == @out, do: @words, else: out), "words-#{lang}.txt"), Enum.join(words, "\n") <> "\n")
      File.write!(Path.join(out, "next-#{lang}.txt"), "\n" <> next_words(lang, words))
      IO.puts("#{lang}: #{length(words)} words")
    end
  end

  defp words(lang, options) do
    ranked = lang |> blend(options.subtitles) |> Enum.filter(&candidate?(&1, lang)) |> Enum.take(options.limit * 2)
    spelling = if options.dictionaries == [], do: attested(lang, ranked), else: check(lang, ranked, options.dictionaries)
    # "Feedback" is a name to the Portuguese dictionary only.
    english = if lang not in ~w(en de), do: check("english-#{lang}", ranked, @languages["en"].dictionaries), else: MapSet.new()
    # "dont" and "voce" are common too, but not how they are written.
    marked = for word <- ranked, plain(word) != word, into: MapSet.new(), do: plain(word)
    # The dictionary lets some of these pass ("thats", "wont").
    unmarked = for word <- ranked, lang == "en", word =~ "'", plain(word) not in @also_words, into: MapSet.new(), do: plain(word)

    nouns = if lang == "de", do: nouns(), else: MapSet.new()

    place = ranked |> Enum.with_index() |> Map.new()
    # "Piu" is no name, but "più" without its accent.
    accented = for word <- ranked, plain(word) != word, place[word] < Map.get(place, plain(word), 0), into: MapSet.new(), do: plain(word)
    spelling = if lang == "en", do: spelling, else: MapSet.reject(spelling, &(name?(&1) and String.downcase(&1) in accented and String.downcase(&1) not in spelling))

    words =
      ranked
      |> Enum.reject(&MapSet.member?(unmarked, &1))
      |> Enum.with_index()
      |> Enum.flat_map(fn {word, rank} -> spell(word, rank, spelling, english, marked, lang) end)
      |> Enum.map(&if(lang == "de" and noun?(&1, nouns), do: String.capitalize(&1), else: &1))
      |> Enum.uniq()

    {words, spelling}
  end

  defp plain(word), do: word |> String.normalize(:nfd) |> String.replace(~r/[\p{Mn}']/u, "")

  # "But" is also a French word, but "the" only slipped in.
  defp foreign?(_word, _rank, nil, _spelling), do: false
  defp foreign?(word, rank, {_, other_rank}, spelling), do: not MapSet.member?(spelling, word) and rank > other_rank * @foreign

  defp name?(word), do: word != String.downcase(word)

  # Words by the weighted average of their log frequencies in both sources.
  defp blend(lang, weight) do
    subtitles = subtitles(lang)
    # Only the English list has the contractions.
    wordfreq = if lang == "en", do: wordfreq(lang), else: Map.merge(wordfreq(lang), contractions(lang))
    wordfreq = if lang == "de", do: sharp_s(wordfreq, subtitles), else: wordfreq
    rarest = fn source -> (source |> Map.values() |> Enum.min()) - 0.7 end
    {no_subtitles, no_wordfreq} = {rarest.(subtitles), rarest.(wordfreq)}

    # The subtitles split contractions ("don 't"), so only wordfreq counts those.
    score = fn word ->
      w = Map.get(wordfreq, word, no_wordfreq)
      if word =~ "'", do: w, else: weight * Map.get(subtitles, word, no_subtitles) + (1 - weight) * w
    end

    (Map.keys(subtitles) ++ Map.keys(wordfreq)) |> Enum.uniq() |> Enum.sort_by(&{-score.(&1), &1})
  end

  # wordfreq writes "groß" as "gross"; the subtitles and sentences know better.
  defp sharp_s(wordfreq, subtitles) do
    sentences = "de" |> sentences() |> Stream.flat_map(& &1) |> Stream.map(&String.downcase/1) |> Stream.filter(&(&1 =~ ~r/ß|ss/u)) |> Enum.frequencies()
    often = fn word -> {Map.get(sentences, word, 0), Map.get(subtitles, word, -99)} end

    respelled =
      for word <- Enum.uniq(Map.keys(sentences) ++ Map.keys(subtitles)), word =~ "ß", swiss = String.replace(word, "ß", "ss"),
          often.(word) > often.(swiss), into: %{}, do: {swiss, word}

    Map.new(wordfreq, fn {word, score} -> {Map.get(respelled, word, word), score} end)
  end

  defp subtitles(lang) do
    code = Map.get(@languages[lang], :opensubtitles, lang)

    counts =
      for line <- "#{@subtitles}/#{code}/#{code}_50k.txt" |> fetch() |> String.split("\n", trim: true) do
        [word, count] = String.split(line, " ")
        {letters(word, lang), String.to_integer(count)}
      end

    total = counts |> Enum.map(&elem(&1, 1)) |> Enum.sum()
    Map.new(counts, fn {word, count} -> {word, :math.log(count / total)} end)
  end

  # Romanian's letters have commas, but are often written with cedillas.
  defp letters(word, "ro"), do: word |> String.replace("ş", "ș") |> String.replace("ţ", "ț")
  # Turkish has an i with a dot and one without, also as capitals.
  defp letters(word, "tr"), do: word |> String.replace(["İ", "i̇"], "i") |> String.replace("I", "ı")
  defp letters(word, _), do: word

  defp capital("i" <> rest, "tr"), do: "İ" <> rest
  defp capital(word, _), do: String.capitalize(word)

  # A list of words for every hundredth of a power of ten, from 1 down.
  defp wordfreq(lang) do
    [_header | buckets] = "#{@wordfreq}/#{Map.get(@languages[lang], :wordfreq, "large_" <> lang)}.msgpack.gz" |> fetch() |> :zlib.gunzip() |> Msgpax.unpack!()
    for {words, i} <- Enum.with_index(buckets), word <- words, into: %{}, do: {letters(word, lang), -i / 100 * :math.log(10)}
  end

  defp candidate?(word, lang) do
    (word =~ @languages[lang].letters or contraction?(word, lang)) and not (word =~ @blocked) and not (word =~ @blocked_in[lang]) and
      (String.length(word) > 2 or word in short(lang)) and not (word =~ ~r/(.)\1\1/u)
  end

  # Where there is no list by hand, the ones that sentences use enough.
  defp short(lang), do: @short[lang] || :persistent_term.get({:short, lang}, nil) || count_short(lang)

  defp count_short(lang) do
    words = lang |> sentences() |> Stream.flat_map(& &1) |> Stream.map(&String.downcase/1) |> Enum.filter(&(&1 =~ ~r/^\p{L}+$/u))
    least = max(length(words) / 20_000, 3)
    short = words |> Enum.filter(&(String.length(&1) < 3)) |> Enum.frequencies() |> Enum.filter(&(elem(&1, 1) >= least)) |> MapSet.new(&elem(&1, 0))
    :persistent_term.put({:short, lang}, short)
    short
  end

  defp contraction?(word, "en"), do: contraction?(word)
  defp contraction?(word, lang), do: lang in ~w(fr it nl) and word =~ ~r/^\p{L}+'\p{L}*$/u

  # Not possessives: any name could have one.
  defp contraction?(word) do
    (word =~ ~r/^(i|you|he|she|it|we|they|that|there|who|what)'(ve|ll|re|d)$/ and word != "who're") or
      word =~ ~r/^(is|are|was|were|do|does|did|has|have|had|wo|would|ca|could|should|ai|must|need)n't$/ or
      word =~ ~r/^(would|could|should|might|must)'ve$/ or
      word in ~w(i'm it's that's he's what's there's let's she's who's here's where's how's when's why's o'clock ma'am y'all)
  end

  # The word as it should be written, or nothing when it isn't one.
  defp spell(word, rank, spelling, english, marked, lang) do
    name = capital(word, lang)

    cond do
      Map.has_key?(@spelled, word) and (Map.has_key?(@short, lang) or not MapSet.member?(spelling, word)) and word not in Map.get(%{"pt" => ~w(usa mac), "es" => ~w(usa un), "it" => ~w(i nato usa un), "fr" => ~w(un), "nl" => ~w(tv uk)}, lang, []) -> [@spelled[word]]
      String.length(word) < 3 or MapSet.member?(spelling, word) -> [if(word =~ ~r/^i'/, do: name, else: word)]
      word =~ "'" and lang != "en" -> [word]
      word =~ "'" -> if rank < 30_000, do: [if(word =~ ~r/^i'/, do: name, else: word)], else: []
      MapSet.member?(spelling, name) -> [if(MapSet.member?(english, word), do: word, else: name)]
      rank < @slang_limit and not MapSet.member?(marked, word) -> [word]
      true -> []
    end
  end

  # macOS has no dictionary for some languages. There, sentences tell which
  # words are names, and whether "cand" is a word or "când" without its accent.
  defp attested(lang, words) do
    {uses, names} =
      lang
      |> sentences()
      |> Enum.reduce({%{}, %{}}, fn [_first | rest], all ->
        Enum.reduce(rest, all, fn word, {uses, names} ->
          lower = String.downcase(word)
          {Map.update(uses, lower, 1, &(&1 + 1)), if(lower != word, do: Map.update(names, lower, 1, &(&1 + 1)), else: names)}
        end)
        _, all -> all
      end)

    accented = for word <- words, plain(word) != word, reduce: %{}, do: (all -> Map.put_new(all, plain(word), word))
    place = words |> Enum.with_index() |> Map.new()

    for word <- words, into: MapSet.new() do
      {seen, other} = {Map.get(uses, word, 0), accented[word]}
      other_seen = Map.get(uses, other, 0)

      cond do
        seen > 7 and names[word] == seen -> String.capitalize(word)
        other == nil -> word
        # Endings often differ by an accent only, so both are words unless one is rare.
        seen < 0.02 * other_seen or (seen == 0 and place[word] > 4 * place[other]) -> other
        true -> word
      end
    end
  end

  # The words, lowercase or capitalized, that a dictionary knows.
  defp check(lang, words, dictionaries) do
    [input, script] = Enum.map(["check-#{lang}", "check-#{lang}.swift"], &Path.join(@cache, &1))
    File.write!(input, words |> Enum.flat_map(&[&1, capital(&1, lang)]) |> Enum.join("\n"))

    File.write!(script, """
    import AppKit
    let words = try! String(contentsOfFile: CommandLine.arguments[1], encoding: .utf8).split(separator: "\\n").map(String.init)
    print(words.filter { word in
        CommandLine.arguments.dropFirst(2).contains {
            NSSpellChecker.shared.checkSpelling(of: word, startingAt: 0, language: $0, wrap: false, inSpellDocumentWithTag: 0, wordCount: nil).location == NSNotFound
        }
    }.joined(separator: "\\n"))
    """)

    {known, 0} = System.cmd("swift", [script, input | dictionaries])
    known |> String.split("\n", trim: true) |> MapSet.new()
  end

  # Example sentences as lists of words, their capitals and punctuation kept.
  defp sentences(lang) do
    code = @languages[lang].tatoeba
    file = Path.join(@cache, "#{code}_sentences.tsv.bz2")
    fetch("#{@tatoeba}/#{code}/#{code}_sentences.tsv.bz2")
    {text, 0} = System.cmd("bzcat", [file])

    text
    |> String.split("\n", trim: true)
    |> Stream.map(fn line ->
      line |> String.split("\t") |> List.last() |> String.replace("’", "'") |> letters(lang) |> then(&Regex.scan(~r/\p{L}+(?:'\p{L}+)*'?|[.,!?;:"()]/u, &1)) |> List.flatten()
    end)
  end

  # "J'ai", "dell'acqua", "zo'n": word counts split these, sentences don't.
  defp contractions(lang) when lang in ~w(fr it nl) do
    counts = lang |> sentences() |> Stream.flat_map(& &1) |> Enum.frequencies()
    total = counts |> Map.values() |> Enum.sum()

    counts
    |> Enum.filter(fn {word, _} -> word =~ ~r/^\p{L}\p{Ll}*'\p{Ll}*$/u and (word =~ ~r/'\p{L}/u or word in ~w(po' Po')) end)
    |> Enum.reduce(%{}, fn {word, count}, all -> Map.update(all, String.downcase(word), count, &(&1 + count)) end)
    |> Enum.filter(fn {_, count} -> count >= total / 120_000 end)
    |> Map.new(fn {word, count} -> {word, :math.log(count / total)} end)
  end

  defp contractions(_), do: %{}

  # German words that sentences mostly write with a capital, away from the start.
  defp nouns do
    "de"
    |> sentences()
    |> Stream.flat_map(&(&1 |> Enum.chunk_every(2, 1, :discard) |> Enum.flat_map(fn [before, word] -> if before =~ ~r/^\p{L}|,/u and word =~ ~r/^\p{L}/u, do: [word], else: [] end)))
    |> Enum.frequencies()
    |> Enum.group_by(fn {word, _} -> String.downcase(word) end)
    |> Map.new(fn {word, forms} ->
      total = forms |> Enum.map(&elem(&1, 1)) |> Enum.sum()
      capital = forms |> Enum.filter(fn {form, _} -> name?(form) end) |> Enum.map(&elem(&1, 1)) |> Enum.sum()
      {word, capital > 0.9 * total}
    end)
  end

  # Compounds follow their last part: "Autobahnbrücke" is a "Brücke".
  defp noun?(word, nouns) do
    lower = String.downcase(word)

    case nouns do
      %{^lower => noun} -> noun
      _ ->
        lower =~ ~r/(ung|ungen|heit|heiten|keit|keiten|schaft|schaften|tion|tionen|tät|täten|ismus)$/u or
          Enum.find_value(3..max(String.length(lower) - 4, 3)//1, false, fn from ->
            tail = String.slice(lower, from..-1//1)
            if String.length(tail) >= 4 and Map.has_key?(nouns, tail), do: {:ok, nouns[tail]}
          end) == {:ok, true}
    end
  end

  # What follows the most common words. "" starts a sentence, "*" is any word.
  defp next_words(lang, words) do
    known = MapSet.new(words)
    place = words |> Enum.take(3000) |> Enum.with_index() |> Map.new(fn {word, i} -> {String.downcase(word), i} end)

    pairs =
      lang
      |> sentences()
      |> Stream.flat_map(fn
        [first | _] = sentence ->
        written = fn word -> if MapSet.member?(known, word) or not MapSet.member?(known, String.downcase(word)), do: word, else: String.downcase(word) end
        [first | rest] = [written.(String.downcase(first)) | tl(sentence)]
        Enum.zip(["" | [first | rest]], [first | rest])
        _ -> []
      end)
      |> Stream.filter(fn {a, b} -> (a == "" or Map.has_key?(place, String.downcase(a))) and Map.get(place, String.downcase(b), 9999) < 1000 and String.downcase(b) not in @heroes and MapSet.member?(known, b) and (not name?(b) or lang == "de" or b in ~w(I I'm I'll I've)) end)
      |> Stream.map(fn {a, b} -> {String.downcase(a), b} end)
      |> Enum.frequencies()

    any = pairs |> Enum.reduce(%{}, fn {{a, b}, n}, all -> if a == "", do: all, else: Map.update(all, b, n, &(&1 + n)) end)
    top = fn counts, least -> counts |> Enum.filter(&(elem(&1, 1) >= least)) |> Enum.sort_by(&{-elem(&1, 1), elem(&1, 0)}) |> Enum.take(3) |> Enum.map(&elem(&1, 0)) end

    pairs
    |> Enum.group_by(fn {{a, _}, _} -> a end, fn {{_, b}, n} -> {b, n} end)
    |> Map.put("*", any)
    |> Enum.map(fn {a, counts} -> {a, top.(counts, 5)} end)
    |> Enum.reject(fn {_, next} -> next == [] end)
    |> Map.new()
    |> Map.merge(Map.new(Map.get(@next_in, lang, %{}), fn {a, next} -> {a, String.split(next)} end))
    |> Enum.sort_by(fn {a, _} -> Map.get(place, a, -1) end)
    |> Enum.map_join(fn {a, next} -> "#{a}\t#{Enum.join(next, " ")}\n" end)
  end

  defp fetch(url) do
    file = Path.join(@cache, url |> String.split("/") |> Enum.take(-1) |> hd())

    unless File.exists?(file) do
      File.write!(file, Req.get!(url, raw: true, retry: :transient, max_retries: 3, receive_timeout: 60_000).body)
    end

    File.read!(file)
  end
end

WordLists.run(System.argv())
