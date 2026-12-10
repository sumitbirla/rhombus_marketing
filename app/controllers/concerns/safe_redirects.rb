# Helpers for public tracking links that redirect visitors.
module SafeRedirects
  extend ActiveSupport::Concern

  private

  # A path on this site ("/sale?x=1"), or nil. Rejects other hosts:
  # "//evil.com", "https://evil.com", "/\evil.com".
  def safe_redirect_path(value)
    path = value.to_s
    return nil unless path.start_with?("/") && !path.start_with?("//") && !path.include?("\\")
    uri = URI.parse(path)
    uri.host.nil? && uri.scheme.nil? ? path : nil
  rescue URI::InvalidURIError
    nil
  end

  # Appends a query string (already encoded) to a URL that may have one.
  def with_query(url, query)
    return url if query.blank?
    url + (url.include?("?") ? "&" : "?") + query
  end

  # utm_* parameters from this request, encoded for a URL.
  def utm_query
    request.query_parameters.select { |k, _| k.to_s.start_with?("utm_") }.to_query
  end
end
