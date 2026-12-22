module ArticlesHelper
  # Renders an Article body (see Article) as escaped HTML: paragraphs,
  # "## " headings and "- " bullet lists. Every piece of text goes through
  # the normal tag helpers, so nothing in the body is treated as HTML.
  #
  # Works line by line within each blank-line-separated block, so a
  # heading directly followed by bullets (no blank line between, the way
  # people naturally write it) still renders as a heading and a list.
  def article_body(text)
    blocks = text.to_s.gsub("\r\n", "\n").split(/\n{2,}/).map(&:strip).reject(&:empty?)
    safe_join(blocks.flat_map { |block| article_block(block) }, "\n")
  end

  private

  def article_block(block)
    lines = block.lines.map(&:strip).reject(&:empty?)
    lines.chunk_while { |a, b| article_line_kind(a) == article_line_kind(b) && article_line_kind(a) != :heading }
         .map { |group| article_group(group) }
  end

  def article_line_kind(line)
    if line.start_with?("## ") then :heading
    elsif line.start_with?("- ") then :bullet
    else :text
    end
  end

  def article_group(lines)
    case article_line_kind(lines.first)
    when :heading then tag.h2(lines.first.delete_prefix("## "))
    when :bullet then tag.ul(safe_join(lines.map { |line| tag.li(line.delete_prefix("- ")) }))
    else tag.p(safe_join(lines, tag.br))
    end
  end
end
