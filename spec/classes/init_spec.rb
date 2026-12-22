# frozen_string_literal: true

require 'spec_helper'

describe 'linux_disable_ipv6' do
  on_supported_os.each do |os, os_facts|
    context "on #{os}" do
      let(:facts) { os_facts }

      it { is_expected.to compile.with_all_deps }

      it 'reports resource coverage' do
        Puppet::Util::Log.level = :notice
        RSpec::Puppet::Coverage.report!
      end

      it 'installs libtirpc' do
        is_expected.to contain_package('libtirpc').with(
          ensure: 'installed',
        )
      end

      it 'creates the IPv6 sysctl configuration and schedules reloads' do
        is_expected.to contain_file('ipv6.conf').with(
          ensure: 'file',
          path: '/etc/sysctl.d/ipv6.conf',
          owner: 'root',
          group: 'root',
          mode: '0644',
        ).with_content(%r{net\.ipv6\.conf\.all\.disable_ipv6 = 1})
                                                .that_notifies('Exec[sysctl -p]')
      end

      it 'reloads sysctl when notified' do
        is_expected.to contain_exec('sysctl -p').with(
          command: 'cat /etc/sysctl.d/*.conf | sysctl -p -',
          path: '/sbin:/bin:/usr/sbin:/usr/bin',
          refreshonly: true,
        ).that_notifies('Exec[dracut -f]')
      end

      it 'rebuilds initramfs when notified' do
        is_expected.to contain_exec('dracut -f').with(
          command: 'dracut -f',
          path: '/sbin:/bin:/usr/sbin:/usr/bin',
          refreshonly: true,
        )
      end

      it 'configures netconfig and disables IPv6 in the network configuration' do
        is_expected.to contain_file_line('netconfig-udp6').with(
          path: '/etc/netconfig',
          match: '^udp6',
          line: 'udp6       tpi_clts      -     inet6    udp     -       -',
        )

        is_expected.to contain_file_line('netconfig-tcp6').with(
          path: '/etc/netconfig',
          match: '^tcp6',
          line: 'tcp6       tpi_cots_ord  -     inet6    tcp     -       -',
        )

        is_expected.to contain_file_line('sysconfig').with(
          path: '/etc/sysconfig/network',
          match: '^NETWORKING_IPV6=',
          line: 'NETWORKING_IPV6=no',
        )
      end

      it 'removes the IPv6 localhost entry when disabling all interfaces' do
        is_expected.to contain_file_line('hosts').with(
          ensure: 'absent',
          path: '/etc/hosts',
          match: '^::1',
          match_for_absence: true,
        )
      end

      context 'when enabling IPv6' do
        let(:params) do
          { disable_ipv6: false }
        end

        it 'sets the sysctl value to enabled' do
          is_expected.to contain_file('ipv6.conf').with_content(
            %r{net\.ipv6\.conf\.all\.disable_ipv6 = 0},
          )
        end
      end

      context 'when specifying an empty interface list' do
        let(:params) do
          { interfaces: [] }
        end

        it 'rejects the empty interface list' do
          is_expected.to compile.and_raise_error(
            %r{No interfaces specified},
          )
        end
      end
    end

    context 'on an unsupported operating system family' do
      let(:facts) do
        {
          'os' => {
            'family' => 'Debian',
            'name' => 'Debian',
            'release' => {
              'major' => '12',
              'full' => '12',
            },
          },
        }
      end

      it 'fails compilation' do
        is_expected.to compile.and_raise_error(
          %r{linux_disable_ipv6 supports osfamily RedHat. Detected osfamily is Debian},
        )
      end
    end
  end
end
