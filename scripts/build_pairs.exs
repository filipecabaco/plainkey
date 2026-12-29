#!/usr/bin/env elixir
# Rebuilds words/pairs-*.txt: which words follow which more often than their own
# frequency explains. Each line is a word, a tab, and the places of the words
# that follow it in words-*.txt with how much likelier they are there, in
# twentieths of a natural logarithm. The line without a word starts sentences.
#
#   elixir scripts/build_pairs.exs [output folder] [folder of sentences to leave out]
#
# Run it after build_wordlists.exs, then pack_words.swift.
# Source: https://tatoeba.org sentences, CC BY 2.0 FR

Mix.install([{:req, "~> 0.7"}])

defmodule Pairs do
  @words Path.expand("../words", __DIR__)
  @cache Path.join(System.tmp_dir!(), "plainkey-wordlists")
  @tatoeba "https://downloads.tatoeba.org/exports/per_language"
  @codes %{
    "cs" => "ces", "da" => "dan", "de" => "deu", "en" => "eng", "es" => "spa", "fi" => "fin", "fr" => "fra", "hu" => "hun", "id" => "ind", "is" => "isl",
    "it" => "ita", "lt" => "lit", "nb" => "nob", "nl" => "nld", "pl" => "pol", "pt" => "por", "ro" => "ron", "sl" => "slv", "sv" => "swe", "tr" => "tur"
  }
  # Seen less often, or little likelier than usual, a pair says nothing.
  @seen 3
  @least 0.5
  @followers 150
  # Too many sentences are about these.
  @heroes ~w(tom mary maria marie sami ziri mennad layla yanni john boston)

  def run(args) do
    out = Enum.at(args, 0) || @words
    left_out = Enum.at(args, 1)
    File.mkdir_p!(out)
    File.mkdir_p!(@cache)

    @codes
    |> Enum.filter(fn {lang, _} -> File.exists?(Path.join(@words, "words-#{lang}.txt")) end)
    |> Task.async_stream(fn {lang, code} -> IO.puts("#{lang}: #{build(lang, code, out, left_out)} pairs") end, timeout: :infinity, max_concurrency: 6)
    |> Stream.run()
  end

  defp build(lang, code, out, left_out) do
    words = Path.join(@words, "words-#{lang}.txt") |> File.read!() |> String.split("\n", trim: true)
    spelled = List.to_tuple(words)
    place = words |> Enum.with_index() |> Enum.reverse() |> Map.new(fn {word, i} -> {word |> String.replace("İ", "i") |> String.downcase(), i} end)
    heroes = MapSet.new(@heroes)

    skip =
      with folder when folder != nil <- left_out, {:ok, text} <- File.read(Path.join(folder, "#{lang}.txt")),
        do: text |> String.split("\n", trim: true) |> MapSet.new(),
        else: (_ -> MapSet.new())

    # Words as numbers: -1 starts a sentence, nil is anything unknown.
    {pairs, singles} =
      code
      |> sentences()
      |> Stream.reject(&MapSet.member?(skip, &1))
      |> Stream.map(&if(lang == "tr", do: &1 |> String.replace("İ", "i") |> String.replace("I", "ı"), else: &1))
      |> Enum.reduce({%{}, %{}}, fn sentence, all ->
        ~r/\p{L}+(?:'\p{L}+)*'?|[.,!?;:"()]/u
        |> Regex.scan(sentence |> String.downcase() |> String.replace("’", "'"))
        |> Enum.reduce({-1, all}, fn [token], {before, {pairs, singles}} ->
          now = if MapSet.member?(heroes, token), do: nil, else: if(token in ~w(. ! ?), do: -1, else: place[token])
          pairs = if before && now && now >= 0, do: Map.update(pairs, {before, now}, 1, &(&1 + 1)), else: pairs
          {now, {pairs, if(now && now >= 0, do: Map.update(singles, now, 1, &(&1 + 1)), else: singles)}}
        end)
        |> elem(1)
      end)

    total = singles |> Map.values() |> Enum.sum()
    befores = Enum.reduce(pairs, %{}, fn {{before, _}, n}, all -> Map.update(all, before, n, &(&1 + n)) end)

    lines =
      pairs
      |> Enum.filter(fn {_, n} -> n >= @seen end)
      # A little less than seen, as rare pairs are partly luck.
      |> Enum.map(fn {{before, now}, n} -> {before, now, n, :math.log((n - 0.75) / (befores[before] + 5) / (singles[now] / total))} end)
      |> Enum.filter(&(elem(&1, 3) >= @least))
      |> Enum.group_by(&elem(&1, 0))
      |> Enum.sort()
      |> Enum.map(fn {before, followers} ->
        followers = followers |> Enum.sort_by(&(-elem(&1, 2))) |> Enum.take(@followers) |> Enum.sort_by(&elem(&1, 1))
        word = if before == -1, do: "", else: String.downcase(elem(spelled, before))
        {word, followers}
      end)

    text = Enum.map(lines, fn {word, followers} -> [word, "\t", Enum.map_intersperse(followers, " ", fn {_, now, _, score} -> "#{now}:#{min(round(score * 20), 255)}" end), "\n"] end)
    File.write!(Path.join(out, "pairs-#{lang}.txt"), text)
    lines |> Enum.map(&length(elem(&1, 1))) |> Enum.sum()
  end

  defp sentences(code) do
    file = Path.join(@cache, "#{code}_sentences.tsv.bz2")
    unless File.exists?(file), do: File.write!(file, Req.get!("#{@tatoeba}/#{code}/#{code}_sentences.tsv.bz2", raw: true, retry: :transient, receive_timeout: 60_000).body)
    {text, 0} = System.cmd("bzcat", [file])
    text |> String.split("\n", trim: true) |> Stream.map(&(&1 |> String.split("\t") |> List.last()))
  end
end

Pairs.run(System.argv())
