require_relative 'vagrant/lib/vagrant'

# Absolute paths on the host machine.
host_vm_dir = File.dirname(File.expand_path(__FILE__))
host_project_dir = ENV['VM_PROJECT_ROOT'] || host_vm_dir
host_config_dir = ENV['VM_CONFIG_DIR'] ? "#{host_project_dir}/#{ENV['VM_CONFIG_DIR']}" : host_project_dir

# Absolute paths on the guest machine.
guest_project_dir = '/vagrant'
guest_vm_dir = ENV['VM_DIR'] ? "/vagrant/#{ENV['VM_DIR']}" : guest_project_dir
guest_config_dir = ENV['VM_CONFIG_DIR'] ? "/vagrant/#{ENV['VM_CONFIG_DIR']}" : guest_project_dir

vm_env = ENV['VM_ENV'] || 'vagrant'

default_config_file = "#{host_vm_dir}/vagrant/vagrant_config.yml"
unless File.exist?(default_config_file)
  raise_message "Configuration file not found! Expected in #{default_config_file}"
end

vconfig = load_config([
  default_config_file,
  "#{host_config_dir}/config.yml",
  "#{host_config_dir}/#{vm_env}.config.yml",
  "#{host_config_dir}/local.config.yml"
])

ensure_plugins(vconfig['vagrant_plugins'])

# Prefer libvirt/QEMU on hosts without VirtualBox (unless the user already
# picked a provider via VAGRANT_DEFAULT_PROVIDER or --provider).
if (ENV['VAGRANT_DEFAULT_PROVIDER'] || '').empty? && which('VBoxManage').nil? && !which('virsh').nil?
  ENV['VAGRANT_DEFAULT_PROVIDER'] = 'libvirt'
end

# Is libvirt the active provider for this run?
libvirt_active = ENV['VAGRANT_DEFAULT_PROVIDER'] == 'libvirt' ||
  ARGV.each_cons(2).any? { |a, b| a == '--provider' && b == 'libvirt' } ||
  ARGV.any? { |a| a == '--provider=libvirt' }

# vagrant-libvirt is only auto-installed when libvirt is actually used, so
# VirtualBox-only hosts never have to build its native dependencies.
ensure_plugins(vconfig.fetch('vagrant_plugins_libvirt', [])) if libvirt_active

Vagrant.configure("2") do |config|

    config.vm.define vconfig['vagrant_machine_name']
    # Networking configuration.
    config.vm.hostname = vconfig['vagrant_hostname']
    # On libvirt the static IP is unreachable from the host (guests get a
    # DHCP address on the libvirt network instead), so skip it for
    # hostsupdater — hostsupdater already adds the DHCP address for libvirt
    # guests automatically.
    config.vm.network :private_network,
      ip: vconfig['vagrant_ip'],
      auto_network: vconfig['vagrant_ip'] == '0.0.0.0' && Vagrant.has_plugin?('vagrant-auto_network'),
      hostsupdater: libvirt_active ? 'skip' : true

    unless vconfig['vagrant_public_ip'].empty?
      config.vm.network :public_network,
        ip: vconfig['vagrant_public_ip'] != '0.0.0.0' ? vconfig['vagrant_public_ip'] : nil
    end

    # SSH options.
    config.ssh.insert_key = false
    config.ssh.forward_agent = true

    # Vagrant box. A provider-specific box (e.g. libvirt on ARM hosts)
    # overrides the default box below.
    config.vm.box = vconfig['vagrant_box']
    if vconfig['vagrant_boxes']
      config.vm.provider :libvirt do |lv, override|
        override.vm.box = vconfig['vagrant_boxes']['libvirt'] if vconfig['vagrant_boxes']['libvirt']
      end
      config.vm.provider :virtualbox do |vb, override|
        override.vm.box = vconfig['vagrant_boxes']['virtualbox'] if vconfig['vagrant_boxes']['virtualbox']
      end
    end

    # Display an introduction message after `vagrant up` and `vagrant provision`.
    config.vm.post_up_message = vconfig.fetch('vagrant_post_up_message', get_default_post_up_message(vconfig))

    # Sync the project root directory to /vagrant
    unless vconfig['vagrant_synced_folders'].any? { |synced_folder| synced_folder['destination'] == '/vagrant' }
      vconfig['vagrant_synced_folders'].push(
        'local_path' => host_project_dir,
        'destination' => '/vagrant'
      )
    end

    # Synced folders. On libvirt, default to rsync: NFS requires host-side
    # export privileges that session (qemu:///session) guests cannot use,
    # and virtiofs needs extra host daemons.
    libvirt_default_type = vconfig.fetch('vagrant_libvirt_synced_folder_type', 'rsync')
    vconfig['vagrant_synced_folders'].each do |synced_folder|
        options = {
            type: synced_folder.fetch('type', vconfig['vagrant_synced_folder_default_type']),
            rsync__exclude: synced_folder['excluded_paths'],
            rsync__args: ['--verbose', '--archive', '--delete', '-z', '--copy-links', '--chmod=ugo=rwX'],
            id: synced_folder['id'],
            create: synced_folder.fetch('create', false),
            mount_options: synced_folder.fetch('mount_options', []),
            nfs_udp: synced_folder.fetch('nfs_udp', false)
        }
        synced_folder.fetch('options_override', {}).each do |key, value|
            options[key.to_sym] = value
        end
        config.vm.synced_folder synced_folder.fetch('local_path'), synced_folder.fetch('destination'), options
        config.vm.provider :libvirt do |_lv, override|
            unless options[:type] == 'nfs' && synced_folder.fetch('libvirt_keep_nfs', false)
              override.vm.synced_folder synced_folder.fetch('local_path'), synced_folder.fetch('destination'),
                type: libvirt_default_type,
                rsync__exclude: synced_folder['excluded_paths'],
                rsync__args: ['--verbose', '--archive', '--delete', '-z', '--copy-links'],
                create: synced_folder.fetch('create', false)
            end
        end
    end

    # Libvirt/QEMU (native on most Linux hosts, works on x86_64 and ARM;
    # falls back to emulation without KVM). GUI on: desktop recipes need a
    # display. The default private network is managed by libvirt itself.
    config.vm.provider :libvirt do |lv|
        lv.title = vconfig['vagrant_hostname']
        lv.memory = vconfig['vagrant_memory']
        lv.cpus = vconfig['vagrant_cpus']
        lv.disk_bus = vconfig.fetch('vagrant_libvirt_disk_bus', 'virtio')
        lv.nic_model_type = vconfig.fetch('vagrant_libvirt_nic_model', 'virtio')
        lv.management_network_name = vconfig.fetch('vagrant_libvirt_mgmt_net', 'vagrant-libvirt')
        lv.management_network_address = vconfig.fetch('vagrant_libvirt_mgmt_net_addr', '192.168.121.0/24')
        lv.graphics_type = vconfig.fetch('vagrant_libvirt_graphics_type', 'spice')
        lv.video_type = vconfig.fetch('vagrant_libvirt_video_type', 'virtio')
    end

    # VirtualBox. GUI on: desktop recipes need a display.
    config.vm.provider :virtualbox do |v|
        v.linked_clone = true
        v.name = vconfig['vagrant_hostname']
        v.memory = vconfig['vagrant_memory']
        v.cpus = vconfig['vagrant_cpus']
        v.customize ['modifyvm', :id, '--natdnshostresolver1', 'on']
        v.customize ['modifyvm', :id, '--ioapic', 'on']
        v.customize ['modifyvm', :id, '--audio', 'none']
        v.gui = vconfig.fetch('vagrant_gui', true)
    end

    config.vm.provision "shell" do |s|
      pub_keys = Dir.glob("#{Dir.home}/.ssh/*.pub").sort
      if pub_keys.empty?
        puts "WARNING: no public key in ~/.ssh, skipping authorized_keys injection"
        s.inline = "true"
      else
        ssh_pub_key = File.readlines(pub_keys.first).first.strip
        s.inline = <<-SHELL
          echo #{ssh_pub_key} >> /home/vagrant/.ssh/authorized_keys
          echo #{ssh_pub_key} >> /root/.ssh/authorized_keys
        SHELL
      end
    end

# ================================== ANSIBLE PROVISIONING
#    https://www.vagrantup.com/docs/provisioning/ansible_common.html
     config.vm.provision "base", type: vagrant_provisioner do |ansible|
        ansible.playbook = "tests/test-base.yml"
        ansible.verbose = true
        ansible.groups = {
            "test_base" => [vconfig['vagrant_machine_name']]
        }
        ansible.extra_vars = {
           box_provider: "vagrant",
           env: "vagrant"
        }
     end

# /================================== ANSIBLE PROVISIONING

    # Allow an untracked Vagrantfile to modify the configurations
    [host_config_dir, host_project_dir].uniq.each do |dir|
        eval File.read "#{dir}/Vagrantfile.local" if File.exist?("#{dir}/Vagrantfile.local")
    end

  end
