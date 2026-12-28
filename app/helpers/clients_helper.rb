module ClientsHelper
  # Tap-to-call link. An extension ("x12", "ext. 12") is left out of the
  # number dialled.
  def phone_link(number, icon: false, **options)
    main, extension = number.split(/\s*(?:ext\.?|x)\s*/i, 2)
    dial = main.gsub(/[^\d+]/, "")
    return number if dial.blank?

    text = icon ? safe_join([ tag.i(class: "fa-solid fa-phone me-1"), number ]) : number
    link_to text, "tel:#{dial}#{",#{extension.gsub(/\D/, "")}" if extension.to_s.match?(/\d/)}", class: "text-decoration-none", **options
  end
end
