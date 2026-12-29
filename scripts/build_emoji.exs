#!/usr/bin/env elixir
# Rebuilds KeyboardExtension/Resources/emoji.txt and emoji-*.txt. In the first,
# lines starting with "#" name a category; the others are an emoji, a tab and its
# version. The others have a line for each emoji in the same order, with its names,
# a tab and its keywords in one language, lowercase and without accents.
# Sources: Unicode's emoji-test.txt and CLDR annotations (Unicode License v3).
#
#   elixir scripts/build_emoji.exs

Mix.install([{:req, "~> 0.7"}])

defmodule Emoji do
  @out Path.expand("../KeyboardExtension/Resources", __DIR__)
  @test "https://unicode.org/Public/emoji/16.0/emoji-test.txt"
  @cldr "https://raw.githubusercontent.com/unicode-org/cldr-json/48.0.0/cldr-json"
  # The languages in Language.swift. European Portuguese only lists what differs,
  # so it goes on top, and Bokmål is under Norwegian.
  @languages Map.merge(Map.new(~w(en es fr de it nl cs da fi ga hu id is lt pl ro sl sv tr nn), &{&1, [&1]}), %{"pt" => ["pt", "pt-PT"], "nb" => ["no"]})
  @skin ~r/[\x{1F3FB}-\x{1F3FF}]/u

  def run do
    emoji =
      get(@test)
      |> String.split("\n")
      |> Enum.flat_map(&line/1)
      # Like iOS, faces and people share a category.
      |> Enum.reject(&(&1 in ["# People & Body", "# Component"]))
      |> Enum.map(&if(&1 == "# Smileys & Emotion", do: "# Smileys & People", else: &1))

    write("emoji", Enum.map(emoji, &if(is_tuple(&1), do: "#{elem(&1, 0)}\t#{elem(&1, 1)}", else: &1)))
    found = Enum.filter(emoji, &is_tuple/1)

    @languages
    |> Task.async_stream(fn {lang, locales} ->
      names = annotations(locales)

      lines =
        for {emoji, _version, name} <- found do
          {title, keywords} = Map.get(names, String.replace(emoji, "\u{FE0F}", ""), {[], []})
          titles = words(if(lang == "en", do: [name | title], else: title))
          Enum.join(titles, " ") <> "\t" <> Enum.join(words(keywords) -- titles, " ")
        end

      write("emoji-#{lang}", lines)
      "#{lang}: #{Enum.count(lines, &(&1 != "\t"))} of #{length(found)} emoji"
    end, timeout: :infinity)
    |> Enum.each(fn {:ok, line} -> IO.puts(line) end)
  end

  defp write(name, lines), do: File.write!(Path.join(@out, name <> ".txt"), Enum.join(lines, "\n") <> "\n")

  defp line("# group: " <> group), do: ["# " <> group]

  defp line(line) do
    with [_, emoji, version, name] <- Regex.run(~r/; fully-qualified\s+# (\S+) E(\S+) (.+)$/u, line),
         false <- emoji =~ @skin do
      [{emoji, version, name}]
    else
      _ -> []
    end
  end

  defp words(texts) do
    texts
    |> Enum.join(" ")
    |> String.normalize(:nfd)
    |> String.replace(~r/\p{Mn}/u, "")
    |> String.downcase()
    # As in Lexicon.fold.
    |> String.replace(~w(ß œ æ ø ł đ ð þ ı), &%{"ß" => "ss", "œ" => "oe", "æ" => "ae", "ø" => "o", "ł" => "l", "đ" => "d", "ð" => "d", "þ" => "th", "ı" => "i"}[&1])
    |> String.split(~r/[^\p{L}\p{N}]+/u, trim: true)
    |> Enum.uniq()
  end

  defp annotations(locales) do
    for locale <- locales,
        {package, root} <- [{"cldr-annotations-full/annotations", "annotations"}, {"cldr-annotations-derived-full/annotationsDerived", "annotationsDerived"}],
        {emoji, entry} <- get("#{@cldr}/#{package}/#{locale}/annotations.json") |> decode() |> get_in([root, "annotations"]),
        reduce: %{} do
      all ->
        key = String.replace(emoji, "\u{FE0F}", "")
        {names, keywords} = Map.get(all, key, {[], []})
        # Keep the name when a regional file only changes the keywords.
        Map.put(all, key, {entry["tts"] || names, Enum.uniq((entry["default"] || []) ++ keywords)})
    end
  end

  defp decode(body) when is_binary(body), do: JSON.decode!(body)
  defp decode(body), do: body

  defp get(url), do: Req.get!(url, retry: :transient, max_retries: 3) |> then(fn %{status: 200, body: body} -> body end)
end

Emoji.run()
