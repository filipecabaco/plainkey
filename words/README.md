# Word lists

`words-*.txt` holds each language's words, most frequent first. `pairs-*.txt`
says how much likelier a word is after another.

## Rebuilding

1. `elixir scripts/build_wordlists.exs` makes `words-*.txt`, and the `next-*.txt`
   files in `KeyboardExtension/Resources/`. It needs a Mac, whose spelling
   dictionary filters out typos and marks names.
2. `elixir scripts/build_pairs.exs` makes `pairs-*.txt`.
3. `scripts/pack_words.swift` turns both into the `.lexicon` files the keyboard
   reads. Its first lines say how to run it.

macOS has no dictionary for Czech, Finnish, Hungarian, Icelandic, Indonesian,
Lithuanian, Norwegian, Romanian and Slovenian. Those lists are checked against
sentences only and may contain misspellings. Irish and Nynorsk have no word
frequencies in the sources, so they have no lists.

Emoji are separate: `elixir scripts/build_emoji.exs` makes `emoji.txt` and
`emoji-*.txt` from Unicode's emoji list and CLDR names, under the Unicode License v3.

## Credits and licence

These lists, and the files made from them in `KeyboardExtension/Resources/`, are
under [CC BY-SA 4.0](https://creativecommons.org/licenses/by-sa/4.0/). If you ship
them, keep these credits and share your changes under the same licence.

- [wordfreq](https://github.com/rspeer/wordfreq) by Robyn Speer, CC BY-SA 4.0.
  It includes data from [Google Books Ngrams](http://books.google.com/ngrams),
  the [Leeds Internet Corpus](http://corpus.leeds.ac.uk/list.html),
  [Wikipedia](http://www.wikipedia.org), [ParaCrawl](https://paracrawl.eu),
  [OpenSubtitles](http://www.opensubtitles.org/) and the freely available
  [SUBTLEX](http://crr.ugent.be/programs-data/subtitle-frequencies) lists by
  Marc Brysbaert et al.
- [FrequencyWords](https://github.com/hermitdave/FrequencyWords)
  (OpenSubtitles 2018), CC BY-SA 4.0
- Sentences from [Tatoeba](https://tatoeba.org), CC BY 2.0 FR, for the next
  words, word pairs, German capitals and contractions
