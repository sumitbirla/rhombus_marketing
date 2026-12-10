class AffiliatesController < ApplicationController
  include SafeRedirects

  layout "single_column"

  # GET /aff/<id>?dest=xxx
  # Counts the click on the campaign, then redirects to dest (a path on
  # this site) or the campaign's destination, keeping utm_* parameters.
  def capture
    campaign = AffiliateCampaign.find_by(id: params[:id].to_s[/\A\d+\z/])

    if campaign
      if cookies[:acid].to_s != campaign.id.to_s
        AffiliateCampaign.update_counters(campaign.id, raw_clicks: 1, unique_clicks: 1)
        cookies[:acid] = campaign.id.to_s
      else
        AffiliateCampaign.update_counters(campaign.id, raw_clicks: 1)
      end
    end

    target = safe_redirect_path(params[:dest]) || campaign&.destination_url.presence || root_path
    redirect_to with_query(target, utm_query), allow_other_host: true
  end

  # GET /ref/<key>?dest=xxx
  def referral
    key = params[:key].to_s
    cookies[:ref_key] = {value: key, expires: 30.days.from_now}
    User.where(referral_key: key).update_all("referral_clicks = referral_clicks + 1") if key.present?

    redirect_to safe_redirect_path(params[:dest]) || root_path
  end

  # GET /fbref/<key>?ddid=xxx&dest=xxx
  def facebook_referral
  end


  def new
    @affiliate = Affiliate.new
  end

  def create
    @affiliate = Affiliate.new(affiliate_params)

    unless verify_recaptcha(:model => @affiliate, :message => "Oh! It's error with reCAPTCHA!")
      return render "new"
    end

    unless @affiliate.valid? @affiliate.valid_password?
      return render "new"
    end

    # check if email is already in database
    user = User.find_by(email: @affiliate.email, domain_id: Rails.configuration.domain_id)
    unless user.nil?
      @affiliate.errors.add(:email, "already exists in our system.")
      return render 'new'
    end

    @affiliate.slug = SecureRandom.uuid
    if @affiliate.save(validate: false)
      user = User.new({
                          name: @affiliate.name,
                          email: @affiliate.email,
                          domain_id: Rails.configuration.domain_id,
                          role_id: Role.find_by(default: true).id,
                          password_digest: BCrypt::Password.create(@affiliate.password),
                          referral_key: SecureRandom.hex(5),
                          affiliate_id: @affiliate.id,
                          status: :active
                      })

      AffiliateCampaign.create(
          affiliate_id: @affiliate.id,
          name: "First Campaign",
          destination_url: "/",
          start_date: DateTime.now,
          end_date: DateTime.now + 1.year
      )

      if user.save
        session[:user_id] = user.id
        user.record_login(request, 'web')
        UserMailer.welcome_email(user.id).deliver_later

        return redirect_to action: 'show', id: @affiliate.id
      end
    end

    render 'new'
  end

  # An affiliate's own page: only the signed-in user who belongs to it.
  def show
    @user = User.find_by(id: session[:user_id])
    return redirect_to(root_path) if @user.nil?

    @affiliate = Affiliate.find(params[:id])
    raise ActiveRecord::RecordNotFound unless @user.affiliate_id == @affiliate.id
  end

  private

  def affiliate_params
    # Public sign-up: contact details only. Never flags or pricing
    # (active, discount_percent, free_shipping, tax_exempt, api_key, ...).
    params.require(:affiliate).permit(:name, :email, :phone, :fax, :contact_person, :website,
                                      :street1, :street2, :city, :state, :zip, :country,
                                      :description, :summary, :tax_id, :password, :password_confirmation)
  end

end
