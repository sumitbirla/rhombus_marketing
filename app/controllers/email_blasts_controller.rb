class EmailBlastsController < ApplicationController
  include SafeRedirects

  # A 1x1 transparent GIF, so the pixel does not depend on the app having
  # public/pixel.gif.
  PIXEL_GIF = Base64.decode64("R0lGODlhAQABAIAAAAAAAP///yH5BAEAAAAALAAAAAABAAEAAAIBRAA7").freeze

  # All links in a blast go through here: count the click, then redirect.
  # dest may be a path on this site, or a full URL that appears in the
  # blast's own body; anything else goes to the home page, so the link
  # cannot be used to send people to arbitrary sites.
  def redirect
    blast = EmailBlast.find_by(uuid: params[:uuid].to_s) if params[:uuid].present?
    if blast
      EmailBlast.update_counters(blast.id, clicks: 1)
      cookies[:ebuuid] = {value: blast.uuid, expires: 1.day.from_now}
    end

    dest = params[:dest].to_s
    if (path = safe_redirect_path(dest))
      redirect_to path
    elsif blast && dest.match?(%r{\Ahttps?://}i) && blast.body.to_s.include?(dest)
      redirect_to dest, allow_other_host: true
    else
      redirect_to root_url
    end
  end

  # When an email is viewed, an embedded transparent image loads this.
  # <img src="<%= web_url %>/pixel?uuid=[UUID]" alt=""/>
  def pixel
    if params[:uuid].present?
      EmailBlast.where(uuid: params[:uuid].to_s).update_all("opens = opens + 1")
    elsif (acid = params[:acid].to_s[/\A\d+\z/])
      AffiliateCampaign.update_counters(acid.to_i, opens: 1)
    end
    response.headers["Cache-Control"] = "no-store"
    send_data PIXEL_GIF, type: "image/gif", disposition: "inline"
  end
end
