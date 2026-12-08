module ApplicationHelper
  # Formats integer minor units as money the way es-MX shows it: "$3,299.00"
  # for MXN, "USD 3,299.00" for any other currency, "—" when unknown.
  def format_money(cents, currency = "MXN")
    return "—" if cents.nil?

    currency = currency.presence || "MXN"
    unit = currency == "MXN" ? "$" : "#{currency} "
    number_to_currency(cents / 100.0, unit: unit, delimiter: ",", separator: ".", precision: 2, format: "%u%n", negative_format: "-%u%n")
  end

  # "+$20.00" / "-$20.00" / "$0.00".
  def format_signed_change(cents, currency = "MXN")
    amount = format_money(cents.abs, currency)
    return "+#{amount}" if cents.positive?
    return "-#{amount}" if cents.negative?

    amount
  end

  # "2026-11-25 09:00:00 UTC", or "—" when nil. This is the no-JavaScript
  # fallback: the visible local time is written by the local_time controller.
  def format_timestamp(time)
    return "—" if time.nil?

    time.utc.strftime("%Y-%m-%d %H:%M:%S UTC")
  end

  # A <time> element carrying the UTC instant so the frontend local_time
  # controller can re-render it in the viewer's own timezone (the browser's
  # OS timezone). The text stays the UTC string, so a browser without
  # JavaScript still reads an unambiguous timestamp. `format` picks the local
  # shape the controller writes (datetime | short | short-seconds); `prefix`
  # puts text in front of the time, as chart tooltips do with a price.
  # Returns "—" when nil.
  def local_time_tag(time, format: "datetime", prefix: nil)
    return format_timestamp(time) if time.nil?

    text = prefix ? "#{prefix} — #{format_timestamp(time)}" : format_timestamp(time)
    time_tag(time.utc, text,
      data: { controller: "local-time", local_time_format_value: format, local_time_prefix_value: prefix }.compact)
  end

  # A price drop is good news (accent); a rise is danger; no change is muted.
  def change_class(cents)
    if cents.negative? then "text-accent"
    elsif cents.positive? then "text-danger"
    else "text-ink/70"
    end
  end

  # A sort header link for the products list. `key` is one of
  # Product::SORT_FIELDS. The active field toggles its direction and is marked
  # aria-current; an inactive field activates with its default direction.
  # Returns an <a> to products_path carrying sort and dir.
  def sort_link(key, label)
    active = @sort == key
    dir = active ? (@dir == "asc" ? "desc" : "asc") : Product.default_sort_direction(key)
    arrow = active ? (@dir == "asc" ? " ▲" : " ▼") : ""
    link_to label + arrow, products_path(sort: key, dir: dir),
      class: "sort-link", "aria-current": active ? "true" : nil
  end
end
