require 'telegram/bot'
require 'dotenv/load'
require 'net/http'
require 'json'
require 'uri'

class CurrencyService
  API_BASE_URL = 'https://open.er-api.com/v6/latest/'.freeze

  def self.convert(amount, from_curr, to_curr)
    from = from_curr.upcase
    to = to_curr.upcase

    url = URI("#{API_BASE_URL}#{from}")
    response = Net::HTTP.get_response(url)

    unless response.is_a?(Net::HTTPSuccess)
      return { success: false, message: "⚠️ Помилка з'єднання з API курсів валют." }
    end

    data = JSON.parse(response.body)

    if data['result'] == 'error' || data['rates'].nil?
      return { success: false, message: "❌ Невідома базова валюта: **#{from}**." }
    end

    rate = data['rates'][to]
    if rate.nil?
      return { success: false, message: "❌ Невідома цільова валюта: **#{to}**." }
    end

    total = (amount * rate).round(2)
    {
      success: true,
      amount: amount,
      from: from,
      to: to,
      rate: rate,
      total: total
    }
  rescue StandardError => e
    { success: false, message: "⚠️ Системна помилка: #{e.message}" }
  end
end

TOKEN = ENV['TELEGRAM_BOT_TOKEN']

unless TOKEN && !TOKEN.strip.empty?
  puts 'ПОМИЛКА: TELEGRAM_BOT_TOKEN не знайдено у файлі .env'
  exit 1
end

# Формати запитів: "10 USD to EUR", "100 UAH PLN", "/convert 50 EUR USD"
CONVERT_REGEX = /\A(?:(?<cmd>\/convert)\s+)?(?<amount>\d+(?:\.\d+)?)\s+(?<from>[a-zA-Z]{3})\s+(?:to\s+)?(?<to>[a-zA-Z]{3})\z/i

puts 'Бот успішно запущений і слухає повідомлення...'

Telegram::Bot::Client.run(TOKEN) do |bot|
  bot.listen do |message|
    next unless message.is_a?(Telegram::Bot::Types::Message) && message.text

    text = message.text.strip

    case text
    when '/start', '/help'
      welcome_text = <<~TEXT
        👋 **Вітаю! Я Бот-Конвертер Валют.**

        💡 **Приклади запитів:**
        `10 USD to EUR`
        `100 UAH PLN`
        `/convert 500 EUR USD`
      TEXT

      bot.api.send_message(
        chat_id: message.chat.id,
        text: welcome_text,
        parse_mode: 'Markdown'
      )

    else
      match = text.match(CONVERT_REGEX)

      if match
        amount = match[:amount].to_f
        from = match[:from]
        to = match[:to]

        if amount <= 0
          bot.api.send_message(
            chat_id: message.chat.id,
            text: '❌ Сума має бути більшою за 0.'
          )
          next
        end

        result = CurrencyService.convert(amount, from, to)

        if result[:success]
          response_text = <<~TEXT
            💱 **Результат конвертації:**
            **#{result[:amount]} #{result[:from]}** = **#{result[:total]} #{result[:to]}**

            📊 Курс: `1 #{result[:from]} = #{result[:rate]} #{result[:to]}`
          TEXT
        else
          response_text = result[:message]
        end

        bot.api.send_message(
          chat_id: message.chat.id,
          text: response_text,
          parse_mode: 'Markdown'
        )
      else
        bot.api.send_message(
          chat_id: message.chat.id,
          text: "⚠️ Некоректний формат.\nПриклад: `10 USD to EUR` або `/help`",
          parse_mode: 'Markdown'
        )
      end
    end
  end
end