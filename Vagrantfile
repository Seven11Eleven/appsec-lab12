# Fedora-VM для лабы. Свой бокс: BOX=имя_из_vagrant_box_list vagrant up
BOX = ENV.fetch("BOX", "fedora/40-cloud-base")

Vagrant.configure("2") do |config|
  config.vm.box = BOX
  config.vm.hostname = "lab11"
  config.vm.network "private_network", ip: "192.168.56.10"
  # rsync-синхронизация работает и с libvirt, и с VirtualBox; секреты в VM не тащим
  config.vm.synced_folder ".", "/vagrant", type: "rsync",
    rsync__exclude: [".git/", ".vagrant/", "secrets/", "certs/"]

  config.vm.provider :libvirt do |p|
    p.memory = 2048
    p.cpus = 2
  end
  config.vm.provider :virtualbox do |p|
    p.memory = 2048
    p.cpus = 2
  end
end
