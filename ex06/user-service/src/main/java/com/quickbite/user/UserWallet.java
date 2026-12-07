package com.quickbite.user;

import jakarta.persistence.*;
import java.math.BigDecimal;

@Entity
@Table(name = "user_wallets")
public class UserWallet {

	@Id
	@GeneratedValue(strategy = GenerationType.IDENTITY)
	private Long id;

	@OneToOne(optional = false)
	@JoinColumn(name = "user_id", unique = true)
	private User user;

	@Column(nullable = false, precision = 15, scale = 2)
	private BigDecimal balance = BigDecimal.ZERO;
}
