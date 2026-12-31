_: {
  # Stack atómico de observabilidad para enerbyserver: Prometheus + node_exporter
  # + Grafana + Loki + Alloy se despliegan juntos porque comparten datasources,
  # red local y secretos. Si en el futuro se necesita granularidad, se puede
  # dividir en server-metrics.nix, server-logs.nix y server-grafana.nix.
  flake.modules.nixos.server-monitoring = { pkgs, ... }: {
    services = {
      prometheus = {
        enable = true;
        listenAddress = "0.0.0.0";
        port = 9090;
        retentionTime = "15d";
        scrapeConfigs = [
          {
            job_name = "prometheus";
            static_configs = [ { targets = [ "127.0.0.1:9090" ]; } ];
          }
          {
            job_name = "node";
            static_configs = [ { targets = [ "127.0.0.1:9100" ]; } ];
          }
          {
            job_name = "loki";
            static_configs = [ { targets = [ "127.0.0.1:3100" ]; } ];
          }
        ];

        exporters.node = {
          enable = true;
          listenAddress = "127.0.0.1";
          port = 9100;
          openFirewall = false;
        };
      };

      grafana = {
        enable = true;
        # Grafana 13 separó los datasources Prometheus/Loki del paquete base.
        declarativePlugins = with pkgs.grafanaPlugins; [
          prometheus
          loki
        ];
        settings = {
          server = {
            http_addr = "0.0.0.0";
            http_port = 3001;
            domain = "enerbyserver";
            root_url = "http://enerbyserver:3001/";
          };
          security = {
            admin_user = "admin";
            admin_password = "$__file{/run/secrets/server/grafana-admin}";
            secret_key = "$__file{/run/secrets/server/grafana-secret-key}";
          };
        };

        provision.datasources.settings = {
          apiVersion = 1;
          datasources = [
            {
              name = "Prometheus";
              type = "prometheus";
              access = "proxy";
              url = "http://127.0.0.1:9090";
              isDefault = true;
            }
            {
              name = "Loki";
              type = "loki";
              access = "proxy";
              url = "http://127.0.0.1:3100";
            }
          ];
        };
      };

      loki = {
        enable = true;
        configuration = {
          auth_enabled = false;
          server = {
            http_listen_address = "0.0.0.0";
            http_listen_port = 3100;
            grpc_listen_address = "127.0.0.1";
            grpc_listen_port = 9096;
          };
          common = {
            path_prefix = "/var/lib/loki";
            replication_factor = 1;
            ring = {
              instance_addr = "127.0.0.1";
              kvstore.store = "inmemory";
            };
            storage.filesystem = {
              chunks_directory = "/var/lib/loki/chunks";
              rules_directory = "/var/lib/loki/rules";
            };
          };
          schema_config.configs = [
            {
              from = "2024-01-01";
              store = "tsdb";
              object_store = "filesystem";
              schema = "v13";
              index = {
                prefix = "index_";
                period = "24h";
              };
            }
          ];
          storage_config.filesystem.directory = "/var/lib/loki/chunks";
          limits_config = {
            allow_structured_metadata = true;
            retention_period = "168h";
          };
          compactor = {
            working_directory = "/var/lib/loki/compactor";
            retention_enabled = true;
            delete_request_store = "filesystem";
          };
        };
      };

      alloy = {
        enable = true;
        extraFlags = [
          "--server.http.listen-addr=127.0.0.1:12345"
          "--disable-reporting"
        ];
      };
    };

    # Grafana (`:3001`), Prometheus (`:9090`) y Loki (`:3100`) quedan
    # accesibles sólo por `tailscale0` (trusted, cifrado con WireGuard) y
    # loopback; no se abren sus puertos en la interfaz LAN
    # (`dendritic.lanInterface`) para evitar HTTP plano en la red local.
    # Alloy→Loki y los datasources de Grafana usan `127.0.0.1`; Loki nunca se
    # abrió en LAN.
    environment.etc."alloy/config.alloy".text = ''
      logging {
        level = "info"
      }

      loki.source.journal "journal" {
        forward_to = [loki.write.default.receiver]
        labels = {
          host = "enerbyserver",
          job = "systemd-journal",
        }
      }

      loki.write "default" {
        endpoint {
          url = "http://127.0.0.1:3100/loki/api/v1/push"
        }
      }
    '';
  };
}
