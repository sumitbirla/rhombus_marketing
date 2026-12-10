class EmailSubscribersController < ApplicationController

  # Public sign-up form. Subscribes the address and adds it to every
  # auto-subscribe list.
  def create
    @email_subscriber = EmailSubscriber.find_or_initialize_by(email: email_subscriber_params[:email].to_s.strip.downcase)
    # Signing up again opts the address back in. A spam complaint is kept:
    # anyone can submit this form for any address.
    @email_subscriber.assign_attributes(opted_out: false, bounces: 0)
    @email_subscriber.assign_attributes(ip_address: request.remote_ip, uuid: SecureRandom.uuid) if @email_subscriber.new_record?

    saved = @email_subscriber.save
    if saved
      EmailList.where(auto_subscribe: true).find_each do |list|
        EmailSubscription.find_or_create_by(email_subscriber_id: @email_subscriber.id, email_list_id: list.id)
      end
    end

    respond_to do |format|
      format.html do
        if saved
          flash[:success] = "Thanks, you're subscribed."
        else
          flash[:error] = @email_subscriber.errors.full_messages.to_sentence
        end

        if (target = safe_redirect_path(params[:redirect]))
          redirect_to target
        else
          redirect_back(fallback_location: root_path)
        end
      end
      format.js
    end
  end

  def one_click_remove
    @email_subscriber = EmailSubscriber.find_by(uuid: params[:uuid])
    @email_subscriber.update_attribute(:opted_out, true) unless @email_subscriber.nil?
  end

  def resubscribe
    @subscriber = EmailSubscriber.find_by(uuid: params[:uuid])
    unless @subscriber.nil?
      @subscriber.update_attribute(:opted_out, false)
      EmailSubscription.where(email_subscriber_id: @subscriber.id).delete_all

      # Only lists people may manage themselves can be chosen here.
      list_ids = EmailList.where(user_managable: true, id: Array(params[:email_list_id])).pluck(:id)
      list_ids.each { |x| EmailSubscription.create(email_list_id: x, email_subscriber_id: @subscriber.id) }
    end
  end


  private

  def email_subscriber_params
    params.require(:email_subscriber).permit(:email)
  end

  # Only a path on this site: "/thanks" or "/thanks?x=1", never another
  # host ("//evil.com", "https://evil.com", "/\\evil.com").
  def safe_redirect_path(value)
    path = value.to_s
    return nil unless path.start_with?("/") && !path.start_with?("//") && !path.include?("\\")
    uri = URI.parse(path)
    uri.host.nil? && uri.scheme.nil? ? path : nil
  rescue URI::InvalidURIError
    nil
  end

end
