/* ************************************************************************** */
/*                                                                            */
/*                                                        :::      ::::::::   */
/*   log.c                                              :+:      :+:    :+:   */
/*                                                    +:+ +:+         +:+     */
/*   By: rarabeto <rarabeto@student.42antananarivo  +#+  +:+       +#+        */
/*                                                +#+#+#+#+#+   +#+           */
/*   Created: 2026/12/05 20:14:13 by rarabeto          #+#    #+#             */
/*   Updated: 2026/12/09 12:00:00 by rarabeto         ###   ########.fr       */
/*                                                                            */
/* ************************************************************************** */

#include "codexion.h"

void	log_state(t_sim *sim, int id, const char *msg)
{
	pthread_mutex_lock(&sim->log_mutex);
	if (!is_stopped(sim))
		printf("%ld %d %s\n", elapsed_ms(sim->start_time), id, msg);
	pthread_mutex_unlock(&sim->log_mutex);
}

void	log_burnout(t_sim *sim, int id)
{
	pthread_mutex_lock(&sim->log_mutex);
	if (!is_stopped(sim))
	{
		set_stop(sim);
		printf("%ld %d burned out\n", elapsed_ms(sim->start_time), id);
	}
	pthread_mutex_unlock(&sim->log_mutex);
}

int	put_err(const char *msg)
{
	ssize_t	written;

	if (!msg)
		return (1);
	written = write(2, msg, strlen(msg));
	(void)written;
	return (1);
}
