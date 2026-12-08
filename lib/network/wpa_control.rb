# frozen_string_literal: true

module Network
  # Request/reply client for one interface's wpa_supplicant control socket.
  #
  # Every method returns the daemon's reply as a raw string — "OK\n",
  # "FAIL\n", an id, a tab-separated table. Making sense of those belongs to
  # the domain parsers (ScanResults, NetworkList, StatusReply); this class
  # owns the side effect and nothing else.
  #
  # No wifi operation here needs root: the socket is group-accessible and the
  # daemon owns wpa_supplicant.conf, persisting it on SAVE_CONFIG.
  #
  # Nothing is ever logged. PSKs and EAP passwords travel through
  # `set_network`, and a log line is a file on disk.
  class WpaControl
    DEFAULT_SOCKET_DIR = '/var/run/wpa_supplicant'

    Error = WpaSocket::Error
    TimeoutError = WpaSocket::TimeoutError
    UnavailableError = WpaSocket::UnavailableError

    # Characters that would end the command or start another one. A value
    # carrying them cannot be sent safely, and the value itself must not
    # appear in the error — it may be a password.
    UNSENDABLE = /[\r\n\0]/

    # wpa_supplicant's grammar splits network variables in two: free-text
    # ones are quoted, keywords and numbers are bare. The table lives here so
    # no caller can forget — an unquoted `ssid Halda 5G` is not a syntax
    # error, it silently sets the SSID to "Halda".
    QUOTED_VARIABLES = %w[ssid psk identity anonymous_identity password phase1 phase2
                          ca_cert client_cert private_key private_key_passwd
                          id_str].freeze

    class << self
      # Interfaces with a live control socket, e.g. ["wlo1"].
      def interfaces(socket_dir: DEFAULT_SOCKET_DIR)
        Dir.children(socket_dir).select { |name| File.socket?(File.join(socket_dir, name)) }.sort
      rescue SystemCallError
        []
      end

      # Block form, closing the socket afterwards; returns the block's value.
      def open(interface:, socket_dir: DEFAULT_SOCKET_DIR, timeout: WpaSocket::DEFAULT_TIMEOUT)
        control = new(interface: interface, socket_dir: socket_dir, timeout: timeout)
        return control unless block_given?

        begin
          yield control
        ensure
          control.close
        end
      end
    end

    attr_reader :interface

    def initialize(interface:, socket_dir: DEFAULT_SOCKET_DIR, timeout: WpaSocket::DEFAULT_TIMEOUT)
      @interface = interface
      @socket = WpaSocket.new(File.join(socket_dir, interface), timeout: timeout)
    end

    def client_path
      @socket.client_path
    end

    def request(command)
      @socket.discard_pending
      @socket.send_message(command)
      @socket.receive
    end

    def close
      @socket.close
    end

    def ping
      request('PING')
    end

    def status
      request('STATUS')
    end

    def signal_poll
      request('SIGNAL_POLL')
    end

    def scan
      request('SCAN')
    end

    def scan_results
      request('SCAN_RESULTS')
    end

    def list_networks
      request('LIST_NETWORKS')
    end

    def add_network
      request('ADD_NETWORK')
    end

    # Quoting follows QUOTED_VARIABLES unless `quote:` says otherwise —
    # pass it explicitly for a variable the table does not know.
    def set_network(id, variable, value, quote: :auto)
      text = value.to_s
      raise ArgumentError, 'wpa_supplicant values may not contain newlines or NUL' if
        text.match?(UNSENDABLE)

      quote = QUOTED_VARIABLES.include?(variable.to_s) if quote == :auto
      request("SET_NETWORK #{id} #{variable} #{quote ? quoted(text) : text}")
    end

    def get_network(id, variable)
      request("GET_NETWORK #{id} #{variable}")
    end

    def select_network(id)
      request("SELECT_NETWORK #{id}")
    end

    def enable_network(id)
      request("ENABLE_NETWORK #{id}")
    end

    def remove_network(id)
      request("REMOVE_NETWORK #{id}")
    end

    def save_config
      request('SAVE_CONFIG')
    end

    def disconnect
      request('DISCONNECT')
    end

    def reconnect
      request('RECONNECT')
    end

    private

    # wpa_supplicant reads a plain "..." value literally, from the first quote
    # to the LAST one, with no unescaping (only the P"..." form unescapes), so
    # a quote or backslash inside a password or SSID goes through as it is.
    def quoted(text)
      %("#{text}")
    end
  end
end
