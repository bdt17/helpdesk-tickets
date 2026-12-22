module MailerHelper
  # A button that survives email clients: a table cell with the color
  # inline, since many clients ignore <style> and CSS on <a> padding.
  def email_button(label, url)
    tag.table(role: "presentation", cellpadding: 0, cellspacing: 0, border: 0, style: "margin: 8px 0 20px;") do
      tag.tr do
        tag.td(style: "background: #0984C0; border-radius: 8px;") do
          link_to label, url, style: "display: inline-block; padding: 12px 22px; font-weight: 600; font-size: 15px; color: #ffffff; text-decoration: none; border-radius: 8px;"
        end
      end
    end
  end
end
