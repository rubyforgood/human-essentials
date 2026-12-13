# Helps emails show the rich text a bank writes (e.g. the distribution and
# deadline reminder email text) the way the bank formatted it.
module EmailRichTextHelper
  # Email templates style their own headings for their own use, and most email
  # clients drop or ignore styles that aren't inline, so give the blocks the
  # rich text editor makes their own inline styles.
  RICH_TEXT_STYLES = {
    "h1" => "font-size: 22px; font-weight: bold; line-height: 1.3; text-align: left; " \
      "text-transform: none; margin: 16px 0 8px 0;",
    "blockquote" => "margin: 0 0 12px 0; padding: 4px 0 4px 12px; border-left: 3px solid #cccccc; color: #555555;",
    "pre" => "margin: 0 0 12px 0; padding: 8px 12px; background-color: #f4f4f4; border-radius: 4px; " \
      "font-family: monospace; font-size: 14px; white-space: pre-wrap;"
  }.freeze

  # Takes rich text HTML that is already safe to show (Action Text sanitizes
  # it) and returns it with the inline styles added.
  def email_rich_text(html)
    fragment = Nokogiri::HTML5.fragment(html.to_s)
    RICH_TEXT_STYLES.each do |tag, style|
      fragment.css(tag).each { |node| node["style"] = [style, node["style"]].compact.join(" ") }
    end
    fragment.to_html.html_safe # rubocop:disable Rails/OutputSafety
  end
end
